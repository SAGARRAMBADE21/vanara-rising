"""Swimming: the figure's logic for deep water, and the blend to the two strokes.
Runs from outside, it writes into the figure's blueprints: python unreal/swim.py
Needs figure.py, swim_moves.py and ripple.py first. All lengths in cm."""
import json

from call import script, use

FIGURE = "/Game/ThirdPerson/Blueprints/BP_ThirdPersonCharacter"
MOVES = "/Game/Characters/Mannequins/Anims/Unarmed/ABP_Unarmed"
BLUEPRINT = "BlueprintToolsets.BlueprintDslToolset/"
ANIMATION = "AnimBlueprintToolset.AnimBlueprintDslToolset/"

VARIABLES = '''
import unreal
edit = unreal.BlueprintEditorLibrary
kinds = dict(Swimming="bool", WaterLevel="real", RippleWait="real", WaterFlow=unreal.Vector.static_struct())
for path, names in (("%s", ("Swimming", "WaterLevel", "RippleWait", "WaterFlow")), ("%s", ("Swimming",))):
    blueprint = unreal.load_asset(path)
    there = [str(n) for n in edit.list_member_variable_names(blueprint)]
    for name in names:
        if name not in there:
            kind = kinds[name]
            edit.add_member_variable(blueprint, name, edit.get_basic_type_by_name(kind) if isinstance(kind, str) else edit.get_struct_type(kind))
    edit.compile_blueprint(blueprint)
"variables ready"
''' % (FIGURE, MOVES)

SAVE = '''
import unreal
for path in ("%s", "%s", "/Game/Swim/Ripple"):
    unreal.BlueprintEditorLibrary.compile_blueprint(unreal.load_asset(path))
[unreal.EditorAssetLibrary.save_asset(path) for path in ("%s", "%s", "/Game/Swim/Ripple")]
''' % (FIGURE, MOVES, FIGURE, MOVES)

# The middle of the figure floats 41 below the surface, so the water stands at the chin.
# It starts to swim where its feet are 125 deep and stands up again where the ground is 105 deep.
LOGIC = '''
(event `Swim`
  (params (On :type Boolean))
  (set `self.Swimming` On)
  (`CharacterMovementComponent.SetMovementMode` :`self` (`self.CharacterMovement`) :`NewMovementMode` (select `bool` On :`false` "MOVE_Falling" :`true` "MOVE_Flying" :!type "EMovementMode Enum"))
  (set `CharacterMovementComponent.MaxAcceleration` (`self.CharacterMovement`) (select `bool` On :`false` 1800.0 :`true` 500.0))
  (set `CharacterMovementComponent.RotationRate` (`self.CharacterMovement`) (`KismetMathLibrary.MakeRotator` 0.0 0.0 (select `bool` On :`false` 500.0 :`true` 170.0))))

(event `self.ReceiveTick`
  (params (DeltaSeconds))
  (bind here (`self.K2_GetActorLocation`))
  (set `self.WaterLevel` -1000000.0)
  (for body (`self.GetOverlappingActors` "/Script/Water.WaterBody")
    (bind water (cast `WaterBody` body))
    (bind (surface normal flow depth found) (`WaterBodyComponent.GetWaterSurfaceInfoAtLocation` (`WaterBody.GetWaterBodyComponent` water) here false))
    (if (and found (> (.z surface) (`self.WaterLevel`)))
      (set `self.WaterLevel` (.z surface))
      (bind (river flows) (cast `WaterBodyRiver` water :!pure true))
      (set `self.WaterFlow` (* flow (select `bool` flows :`false` 0.0 :`true` 1.0)))))
  (bind speed (`MovementComponent.Velocity` (`self.CharacterMovement`)))
  (set `self.RippleWait` (- (`self.RippleWait`) DeltaSeconds))
  (if (and (< (`self.RippleWait`) 0.0) (> (- (`self.WaterLevel`) (.z here)) -80.0) (or (`self.Swimming`) (> (`KismetMathLibrary.VSizeXY` speed) 60.0)))
    (set `self.RippleWait` (select `bool` (> (`KismetMathLibrary.VSizeXY` speed) 100.0) :`false` 0.9 :`true` 0.36))
    (bind front (+ here (* (`self.GetActorForwardVector`) (select `bool` (and (`self.Swimming`) (> (`KismetMathLibrary.VSizeXY` speed) 100.0)) :`false` 0.0 :`true` 45.0))))
    (`|SpawnActorFromClass` "/Game/Swim/Ripple.Ripple_C" (`KismetMathLibrary.MakeTransform` (`KismetMathLibrary.MakeVector` (.x front) (.y front) (+ (`self.WaterLevel`) 3.0)) (`KismetMathLibrary.MakeRotator` 0.0 0.0 0.0) (0.7 0.7 1)) "AlwaysSpawn"))
  (if (`self.Swimming`)
    (bind (hit ground) (`KismetSystemLibrary.LineTraceSingle` here (- here (0 0 500)) "TraceTypeQuery1" false _ "None" true))
    (bind (blocking inside time distance) (`GameplayStatics.BreakHitResult` hit))
    (bind rise (- (- (`self.WaterLevel`) 41.0) (.z here)))
    (if (or (> rise 100000.0) (< rise -60.0) (and ground (< (+ rise 41.0 distance) 105.0)))
      (`self.Swim` false)
      (else
        (set `MovementComponent.Velocity` (`self.CharacterMovement`) (`KismetMathLibrary.MakeVector` (.x speed) (.y speed) (`KismetMathLibrary.FInterpTo` (.z speed) (`KismetMathLibrary.FClamp` (* rise 3.0) -120.0 160.0) DeltaSeconds 4.0)))
        (`self.K2_AddActorWorldOffset` (* (`KismetMathLibrary.ClampVectorSize` (`self.WaterFlow`) 0.0 150.0) DeltaSeconds) true false)))
    (elif (and (> (- (`self.WaterLevel`) (.z here)) 35.0) (< (.z speed) 50.0))
      (`self.Swim` true)
      (else
        ; Water up to the chest slows the walk
        (set `CharacterMovementComponent.MaxWalkSpeed` (`self.CharacterMovement`) (`KismetMathLibrary.MapRangeClamped` (- (`self.WaterLevel`) (.z here)) -70.0 30.0 550.0 230.0))))))
'''


# A ring grows from 0.7 to 4 m in three seconds and fades meanwhile
RING = '''
(event `self.ReceiveBeginPlay`
  (`self.SetActorEnableCollision` false))

(event `self.ReceiveTick`
  (params (DeltaSeconds))
  (bind age (/ (`self.GetGameTimeSinceCreation`) 3.0))
  (bind wide (+ 0.7 (* 3.3 (`KismetMathLibrary.MultiplyMultiply_FloatFloat` age 0.75))))
  (`self.SetActorScale3D` (`KismetMathLibrary.MakeVector` wide wide 1.0))
  (`PrimitiveComponent.SetCustomPrimitiveDataFloat` :`self` (`self.StaticMeshComponent`) :`DataIndex` 0 :`Value` age)
  (`PrimitiveComponent.SetCustomPrimitiveDataFloat` :`self` (`self.StaticMeshComponent`) :`DataIndex` 1 :`Value` (* (+ (.x (`self.K2_GetActorLocation`)) (* (.y (`self.K2_GetActorLocation`)) 1.7)) 0.0137)))
'''

# Out of the water a jump lifts the figure over the edge of a steep bank
JUMP = ("(`self.Jump` :!label _label)", """(if (`self.Swimming`)
      (`self.Swim` false)
      (`self.LaunchCharacter` (0 0 560) false true)
      (else
        (`self.Jump` :!label _label)))""")
STATE = ("(set `self.IsFalling` (`NavMovementComponent.IsFalling` (`self.MovementComponent`)))",
         "(set `self.IsFalling` (`NavMovementComponent.IsFalling` (`self.MovementComponent`)))\n"
         "          (set `self.Swimming` (`NavMovementComponent.IsFlying` (`self.MovementComponent`)))")
STROKES = ("(bind Root_0 (`Root` :`Result` ControlRig_0))", """(bind Tread (`SequencePlayer` :`Sequence` /Game/Swim/Tread.Tread))
  (bind Crawl (`SequencePlayer` :`Sequence` /Game/Swim/Crawl.Crawl))
  (bind Stroke (`BlendListByBool` :`bActiveValue` (`self.ShouldMove`) :`BlendPose_0` Crawl :`BlendPose_1` Tread :`BlendTime` [0.45 0.6] :`BlendType` HermiteCubic))
  (bind Wet (`BlendListByBool` :`bActiveValue` (`self.Swimming`) :`BlendPose_0` Stroke :`BlendPose_1` ControlRig_0 :`BlendTime` [0.35 0.3] :`BlendType` HermiteCubic))
  (bind Root_0 (`Root` :`Result` Wet))""")


def tool(name, **given):
    return json.loads(use(name, **given)[0])["returnValue"]


def change(kind, path, old, new, sign):
    """Replaces one piece of a blueprint, unless it is already there."""
    now = tool(kind + "Read", assetPath=path)
    if sign in now["dsl"]:
        return "already there"
    done = tool(kind + "Edit", assetPath=path, edits=[{"oldString": old, "newString": new}], revision=now["revision"])
    return done.get("warnings") or "written"


print(script(VARIABLES))
print(tool(BLUEPRINT + "Write", assetPath="/Game/Swim/Ripple", dsl=RING)["revision"])
print(tool(BLUEPRINT + "Write", assetPath=FIGURE, dsl=LOGIC)["revision"])
print("jump:", change(BLUEPRINT, FIGURE, *JUMP, "self.LaunchCharacter"))
print("state:", change(BLUEPRINT, MOVES, *STATE, "self.Swimming"))
print("strokes:", change(ANIMATION, MOVES, *STROKES, "Swim/Crawl"))
print(script(SAVE))
