# Enemy review · 3b9374f

**Hold the merge.** Two behaviors need fixes in the four ordinary enemies. A third issue concerns how the spawner brings reinforcements into a running fight.

I tested the enemy commit with the spawner from main at `51775e9`, Godot 4.8 stable, Jolt, 60 physics ticks per second, the real Combatant and StrikeExecutor, and the fighter from `game/tests/fixtures/enemies`. The character GLBs and production encounters.json were absent. Godot used CharacterModel stand-ins. The placements below are test cases.

## 1. A wolf runs over a deep drop

**Blocker** · `game/actors/enemies/enemy.gd` lines 281–300

The ray checks the ground 0.90 m ahead of a wolf. A shelf 1.5 m lower passes that check. Once the wolf leaves the upper platform, line 283 allows full horizontal movement while airborne. At 9 m/s it overshoots the shelf and lands 10 m below home. The 60 m rescue never fires.

Use the existing enemy test fixture and run this in `run()`.

```gdscript
fresh(0.0)
block(Vector3(0,-5,0), Vector3(20,10,20))
block(Vector3(0,-6.5,-11), Vector3(20,10,2))
block(Vector3(0,-5,-25), Vector3(20,10,10))
block(Vector3(0,-10.5,0), Vector3(100,1,100))
var wolf := enemy(&"shade_wolf", Vector3.ZERO)
fighter(Vector3(0,0,-21))
await ticks(240)
check(wolf.position.y >= -3.0, "the wolf respects the drop")
```

Observed y ≈ −10. Shelf widths 0.5, 1, 1.5, 2, 2.5 and 3 m all led to a fall past −3 m. The 4 m shelf held the wolf. Check the landing surface for the current speed or limit horizontal travel until grounded. Keep the existing safe 2 m descent test.

## 2. Enemies begin attacks through solid cover

**Blocker** · `game/actors/enemies/enemy_senses.gd` lines 65–68, 83–84 and 103, `enemy_brain.gd` lines 135–161 and 217–227

The 0.4 s grace period marks a remembered target visible and exposes its live position. An attacker starts a windup behind a wall and follows the player through it. The shared `game/combat/strike_executor.gd` lines 10, 103 and 113 only check combat layers for contact.

```gdscript
fresh()
block(Vector3(-4.92,2,-1.1), Vector3(10,4,0.2))
var hero := fighter(Vector3(0.36,0,-2.2))
var foe := enemy(&"raider", Vector3.ZERO)
foe.brain.changed.connect(func(_from, to):
    if to in [TELEGRAPH, STRIKE]:
        print(to, " direct sight ", foe.senses._sees(hero), " visible ", foe.senses.visible))
await reaches(foe, APPROACH, 1.0)
for i in 10:
    hero.position.x = 0.36 - (i+1)*0.12
    await physics_frame
await ticks(95)
check(hero.combatant.health == hero.combatant.max_health, "cover blocks damage")
```

The ray was blocked at both TELEGRAPH and STRIKE. At TELEGRAPH, visible was still true. The raider dealt 12 damage. The brute dealt 18, the wolf 9 and the spear 20 (spear setup uses z = −3.8 for the fighter and −1.9 for the wall). In a second run with cover reached during windup, all four still hit.

Require a clear ray to start a melee attack and use the last seen position after losing sight. Coordinate contact checks with the combat owner for targets that reach cover during windup. Preserve the attack timing and recovery.

## 3. A later wave can patrol indefinitely

**Encounter integration risk** · `game/actors/enemies/encounter_spawner.gd` lines 56–82, `enemy_brain.gd` lines 103–122, `enemy.gd` lines 303–317

On a flat floor, put the player at (0,0,25) and run the following encounter. Defeat the first raider there and stay still.

```json
[{"id":"scouts","position":[0,0,0],"radius":28,"waves":[
  [{"kind":"raider","offset":[0,0,27]}],
  [{"kind":"raider","offset":[2,0,-4]},{"kind":"raider","offset":[-2,0,-4]}]
],"flag":"encounter/scouts"}]
```

Both reinforcements stayed in PATROL for all 3,600 ticks, with two enemies remaining. The first fight ended before they subscribed to its outcome. Their patrol destinations are at most 6 m from home, and the 20 m sight radius cannot span the remaining gap. Approaching them still works. This is a risk for authored placements, not proof that the actual scouts encounter stalls. Give later waves the last fight location to investigate or constrain placements. Keep first-wave perception intact.

## Integration checks

The full command `python3 tools/run_tests.py --godot /tmp/godot48/Godot_v4.8-stable_linux.x86_64` ended with **24 of 24 passed**. This included all eight enemy, spawner and boulder tests, the two combat tests and the 12-enemy, 60-second soak within the enemy suite. The additional cliff, cover and wave cases above ran separately. The fixed-step probes occasionally printed a Jolt job queue warning and finished with exit code 0. Bosses were outside this review.

With the real spawner and enemy scene, three defeats produced three out_of_fight signals, three shards and one clear. Kneeling and restoring after the clear produced no new enemies. With fresh flags, kneeling after wave one removed the active wave. Restoring restarted with one raider whose reward was false. Completing the retry gave four defeat signals, three shards and one clear across the two attempts.
