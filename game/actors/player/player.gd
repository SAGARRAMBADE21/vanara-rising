extends CharacterBody3D
## Hanuman, or Sugriva in the duel. Reads the input, owns all movement and decides what the fighter does.

const WALK := 2.2
const RUN := 6.5
const SPRINT := 11.0
const ACCEL := 70.0
const BRAKE := 80.0
const AIR_ACCEL := 16.0
const TURN := 18.0
const STEP := 0.4
const SNAP := 0.4

const RISE_GRAVITY := 22.0
const FALL_GRAVITY := 34.0
const MAX_FALL := 45.0
const JUMP_HEIGHT := 2.2
const COYOTE := 6
const JUMP_BUFFER := 8
## A press shorter than this many ticks is a tap: a normal jump, an uncharged heavy blow.
const TAP := 9
const LEAP_FULL := 54
const LEAP_REACH: Array[float] = [18.0, 30.0, 55.0]
const LEAP_HEIGHT: Array[float] = [4.5, 7.0, 12.0]
const HARD_LANDING := 16.0

const ACTION_BUFFER := 10
const DODGE_TICKS := 25
const DODGE_STAMINA := 18.0
const LUNGE_RANGE := 4.0
const LUNGE_STOP := 1.2
const CHAIN_TICKS := 20
const HEAVY_FULL := 48
const HEAVY_BONUS := 0.8
const PLUNGE_HANG := 6
const PLUNGE_SPEED := 34.0
## Sprinting takes stamina only while an enemy is this near.
const FIGHT_RANGE := 15.0
const SPRINT_STAMINA := 12.0
const REST_STAMINA := 25.0

const MAX_PRANA := 3.0
const PRANA_PER_HIT := 0.2
const FOCUS_TICKS := 60
const FOCUS_HEAL := 0.45
const FOOD := {&"lotus": 40.0, &"mango": 15.0}

const CLIMB_SPEED := 3.2
const MANTLE_TICKS := 18
const RADIUS := 0.42
const WALL_REACH := 1.1
const WORLD := 1
const CLIMB := 1 << 6

const KNEEL_TICKS := 150
const VOID_Y := -120.0
## The cave lies at -300, so below VOID_Y he must also be this far under the ground he last stood on.
const VOID_DROP := 100.0
const LONG_AGO := 1 << 30
const BUTTONS: Array[StringName] = [&"jump", &"dodge", &"attack_light", &"attack_heavy", &"guard", &"focus", &"interact"]

static var LIGHT: Array[AttackDef] = [
	_attack({"id": &"light_1", "stamina": 8.0, "lunge": 2.0}),
	_attack({"id": &"light_2", "windup": 10, "damage": 11.0, "stamina": 8.0, "lunge": 2.0, "anim": &"attack_2"}),
	_attack({"id": &"light_3", "windup": 14, "active": 6, "recovery": 22, "damage": 18.0, "stamina": 10.0, "reach": 0.9,
			"radius": 0.6, "knockback": 5.0, "poise": 20.0, "lunge": 2.0, "anim": &"attack_3"}),
]
static var HEAVY := _attack({"id": &"heavy", "windup": 18, "active": 6, "recovery": 26, "damage": 30.0, "stamina": 20.0,
		"reach": 1.0, "radius": 0.7, "knockback": 8.0, "poise": 40.0, "heavy": true, "lunge": 2.0, "anim": &"heavy"})
static var SHOCK := _attack({"id": &"ground_shock", "windup": 0, "active": 3, "recovery": 26, "damage": 40.0, "stamina": 20.0,
		"reach": 0.0, "from_body": true, "radius": 4.0, "knockback": 10.0, "poise": 60.0, "heavy": true, "parryable": false, "anim": &"land"})
static var CHARGE := _attack({"id": &"shoulder_charge", "windup": 4, "active": 18, "recovery": 14, "damage": 20.0, "stamina": 16.0,
		"reach": 0.2, "radius": 0.8, "knockback": 9.0, "poise": 40.0, "heavy": true, "lunge": 7.0, "anim": &"sprint"})

var leap_level := 1:
	set(value):
		leap_level = clampi(value, 1, 3)
var can_focus := false
var can_charge := false
var ember_shards := 0
var prana := MAX_PRANA
var character: StringName = &"hanuman"

## move, dodge, plunge, focus, climb, mantle or kneel. A strike runs inside move.
var _state: StringName = &"move"
var _clock := 0
var _control := true
var _held: Dictionary[StringName, bool] = {}
var _age: Dictionary[StringName, int] = {}
var _muted: Dictionary[StringName, bool] = {}
var _wish := Vector3.ZERO

var _ground_y := 0.0
var _air := 0
var _jumped := false
var _takeoff := false
var _leaping := false
## Ticks that jump and the heavy attack have been held for, -1 when they are not.
var _leap_hold := -1
var _heavy_hold := -1
var _sprinting := false
var _winded := false
var _guard_up := false
var _guard_fresh := false
var _push := Vector3.ZERO
var _dodge_way := Vector3.ZERO
var _swing_heavy := false
var _lunge := Vector3.ZERO
var _lunge_left := 0
var _chain := 0
var _chain_left := 0
var _wall := Vector3.ZERO
var _no_cling := 0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _pose: StringName = &""

var _checkpoint_id: StringName = &""
var _checkpoint := Vector3.ZERO
var _checkpoint_yaw := 0.0
## Instance id, interact_id and prompt of what is in reach, or empty.
var _focused: Array = []

@onready var _model: CharacterModel = $CharacterModel
@onready var _combatant: Combatant = $Combatant
@onready var _executor: StrikeExecutor = $StrikeExecutor
@onready var _body_shape: CollisionShape3D = $Body
@onready var _reach: Area3D = $Reach
@onready var _rig: CameraRig = $CameraRig


static func _attack(values: Dictionary) -> AttackDef:
	var def := AttackDef.new()
	for key: String in values:
		def.set(key, values[key])
	return def


func _ready() -> void:
	floor_max_angle = deg_to_rad(50.5)
	floor_constant_speed = true
	floor_snap_length = SNAP
	_model.setup(character)
	_executor.setup(self, _combatant, _model)
	_combatant.health_changed.connect(Events.player_health.emit)
	_combatant.stamina_changed.connect(Events.player_stamina.emit)
	_combatant.staggered.connect(_on_staggered)
	_combatant.pushed.connect(_on_pushed)
	_combatant.defeated.connect(_kneel)
	_executor.phase_changed.connect(_on_phase_changed)
	_executor.landed.connect(_on_landed)
	Events.combat_outcome.connect(_on_outcome)
	Events.item_collected.connect(_on_item_collected)
	Events.checkpoint_reached.connect(func(id: StringName, at: Vector3) -> void: set_checkpoint(id, at, rotation.y))
	_checkpoint = global_position
	_checkpoint_yaw = rotation.y
	_ground_y = global_position.y
	_forget_input()
	Events.player_health.emit(_combatant.health, _combatant.max_health)
	Events.player_stamina.emit(_combatant.stamina, _combatant.max_stamina)
	Events.player_prana.emit(prana, MAX_PRANA)


func _notification(what: int) -> void:
	# The button that closes the pause menu must not make him jump.
	if what == NOTIFICATION_UNPAUSED and is_node_ready():
		_forget_input()
		_sync_rig()


func get_combatant() -> Combatant:
	return _combatant


## hanuman or sugriva. Another character starts fresh.
func setup(id: StringName) -> void:
	character = id
	if not is_node_ready():
		return
	if _state != &"kneel":
		_clear()
		_combatant.revive()
	_model.release(_pose)
	_pose = &""
	_model.setup(id)


## Off for dialogue and cinematics: he stops, nothing can hurt him and no press is kept for later.
func set_control(enabled: bool) -> void:
	_control = enabled
	_combatant.immune = not enabled
	if enabled:
		_forget_input()
	else:
		_stop()
	_sync_rig()


func teleport(at: Vector3, yaw: float) -> void:
	global_position = at
	rotation.y = yaw
	velocity = Vector3.ZERO
	_ground_y = at.y
	_clear()
	reset_physics_interpolation()
	_rig.reset(yaw)
	if _checkpoint_id == &"":
		_checkpoint = at
		_checkpoint_yaw = yaw


func set_checkpoint(id: StringName, at: Vector3, yaw: float) -> void:
	_checkpoint_id = id
	_checkpoint = at
	_checkpoint_yaw = yaw


func save_key() -> String:
	return "player"


func snapshot() -> Dictionary:
	return {"leap_level": leap_level, "can_focus": can_focus, "can_charge": can_charge, "ember_shards": ember_shards}


## Takes all of it or nothing. JSON gives numbers back as floats.
func restore(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var level: Variant = value.get("leap_level")
	var shards: Variant = value.get("ember_shards")
	for number: Variant in [level, shards]:
		if typeof(number) not in [TYPE_INT, TYPE_FLOAT] or number != floorf(number):
			return false
	if level < 1 or level > 3 or shards < 0 or not value.get("can_focus") is bool or not value.get("can_charge") is bool:
		return false
	leap_level = int(level)
	ember_shards = int(shards)
	can_focus = value["can_focus"]
	can_charge = value["can_charge"]
	return true


func _physics_process(delta: float) -> void:
	_read_input()
	if is_on_floor():
		_ground_y = global_position.y
	if global_position.y < minf(VOID_Y, _ground_y - VOID_DROP) and _state != &"kneel":
		teleport(_checkpoint, _checkpoint_yaw)
	_air = 0 if is_on_floor() else _air + 1
	if is_on_floor():
		_jumped = false
	_no_cling = maxi(_no_cling - 1, 0)
	if not _executor.busy():
		_chain_left = maxi(_chain_left - 1, 0)

	if _state == &"focus":
		_focus()
	if _state == &"move":
		_decide()
	_update_guard()
	match _state:
		&"move":
			_steer(delta)
			_move(delta)
		&"dodge":
			_roll(delta)
		&"plunge":
			_dive(delta)
		&"climb":
			_climb(delta)
		&"mantle":
			_climb_over()
		_:
			_brake(delta)
			_move(delta)
			if _state == &"kneel":
				_clock += 1
				if _clock >= KNEEL_TICKS:
					_rise()
	if _state != &"move":
		_sprinting = false
	_executor.tick()
	_raise_late_guard()
	_show()
	_look_around()


# --- Input


func _read_input() -> void:
	for button in BUTTONS:
		var pressed := Input.is_action_just_pressed(button)
		var held := Input.is_action_pressed(button)
		if _muted.has(button) and not pressed and not held:
			_muted.erase(button)
		var heard := _control and not _muted.has(button)
		_held[button] = held and heard
		_age[button] = 0 if pressed and heard else mini(_age[button] + 1, LONG_AGO)
	if _age[&"guard"] == 0:
		_guard_fresh = _combatant.can_act()
	_wish = Vector3.ZERO
	if _control and _combatant.can_act():
		var stick := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		_wish = Vector3(stick.x, 0.0, stick.y).rotated(Vector3.UP, _rig.yaw)


func _recent(button: StringName, ticks: int) -> bool:
	return _age[button] <= ticks


## All but the guard: its counter window counts from the press, whatever he does meanwhile.
func _forget_presses() -> void:
	for button in BUTTONS:
		if button != &"guard":
			_age[button] = LONG_AGO


## Nothing pressed before now counts, and a button still down has to be let go first.
func _forget_input() -> void:
	_forget_presses()
	_age[&"guard"] = LONG_AGO
	_drop_charges()
	_guard_fresh = false
	_guard_up = false
	_combatant.set_guard(false)
	for button in BUTTONS:
		_held[button] = false
		if Input.is_action_pressed(button) or Input.is_action_just_pressed(button):
			_muted[button] = true
		else:
			_muted.erase(button)


func _drop_charges() -> void:
	if _leap_hold > TAP:
		Events.player_leap_charge.emit(0.0)
	_leap_hold = -1
	if _heavy_hold >= 0:
		_heavy_hold = -1
		_model.stop_act()


## Drops strike, roll, leap and plunge. In the air he falls straight down, on a wall he holds on.
func _stop() -> void:
	_forget_input()
	_executor.cancel()
	_model.stop_act()
	_combatant.clear_windows()
	velocity = Vector3(0.0, 0.0 if _state == &"plunge" else minf(velocity.y, 0.0), 0.0)
	if _state in [&"dodge", &"plunge", &"focus"]:
		_state = &"move"
	_push = Vector3.ZERO
	_lunge_left = 0
	_chain_left = 0
	_leaping = false
	_sprinting = false


## Ends everything he is doing, but not a defeat.
func _clear() -> void:
	_stop()
	_state = &"kneel" if _combatant.is_defeated() else &"move"
	floor_snap_length = SNAP
	_winded = false
	_no_cling = 0
	_air = 0


# --- Decisions


func _decide() -> void:
	if not _combatant.can_act():
		return
	if _recent(&"dodge", ACTION_BUFFER) and is_on_floor() and _executor.phase() in [&"idle", &"recovery"] \
			and _combatant.spend_stamina(DODGE_STAMINA):
		_begin_dodge()
		return
	if _executor.busy():
		return
	_decide_strike()
	if _state != &"move" or _executor.busy() or _heavy_hold >= 0:
		return
	if can_focus and _recent(&"focus", ACTION_BUFFER) and _held[&"focus"] and is_on_floor() and prana >= 1.0 \
			and _combatant.health < _combatant.max_health:
		_drop_charges()
		_forget_presses()
		_state = &"focus"
		_clock = 1  # This tick counts.
		return
	_decide_jump()
	if _leap_hold < 0:
		_decide_climb()


func _decide_strike() -> void:
	if _recent(&"attack_heavy", ACTION_BUFFER) and _heavy_hold < 0:
		if is_on_floor():
			if _combatant.stamina >= HEAVY.stamina:
				_drop_charges()
				_forget_presses()
				_heavy_hold = 0
				# Slowly through the part of the blow where the gada goes up.
				_model.act(HEAVY.anim, HEAVY_FULL / 60.0 * 3.0)
		elif leap_level >= 3 and _combatant.stamina >= SHOCK.stamina:
			_drop_charges()
			_forget_presses()
			_state = &"plunge"
			_clock = 0
			_leaping = false
			_model.act(HEAVY.anim, 1.0)
			return
	if _heavy_hold >= 0:
		if _held[&"attack_heavy"] and _heavy_hold < HEAVY_FULL:
			_heavy_hold += 1
			return
		var charge := clampf(float(_heavy_hold - TAP) / (HEAVY_FULL - TAP), 0.0, 1.0)
		_heavy_hold = -1
		_model.stop_act()
		_strike(HEAVY, 1.0 + charge * HEAVY_BONUS)
	elif _recent(&"attack_light", ACTION_BUFFER):
		if _sprinting and can_charge and is_on_floor():
			_strike(CHARGE)
			return
		var step := _chain if _chain_left > 0 else 0
		if _strike(LIGHT[step]):
			_chain = (step + 1) % LIGHT.size()
			_chain_left = CHAIN_TICKS


func _strike(def: AttackDef, power := 1.0) -> bool:
	if _combatant.stamina < def.stamina:
		return false
	_drop_charges()
	var target := _lock_target()
	if not target:
		target = _nearest_enemy(LUNGE_RANGE, _wish if def == CHARGE else Vector3.ZERO)
	var way := _wish if _wish else -global_basis.z
	# With nobody to reach, a full lunge would carry him past the edge he stands on.
	var metres := def.lunge if def == CHARGE else def.lunge * 0.5
	if target:
		var gap := target.global_position - global_position
		gap.y = 0.0
		if gap:
			way = gap
		metres = clampf(gap.length() - LUNGE_STOP, 0.0, def.lunge)
	way = way.normalized()
	rotation.y = atan2(-way.x, -way.z)
	_executor.power = power * (1.0 + minf(ember_shards * 0.02, 0.4)) * (1.25 if leap_level >= 3 else 1.0)
	_swing_heavy = def.heavy
	if not _executor.start(def):
		return false
	_forget_presses()
	_chain_left = 0
	# A lunge has arrived when the blow lands. The charge strikes on its way.
	_lunge_left = def.windup + (def.active if def == CHARGE else 0)
	_lunge = way * metres * Engine.physics_ticks_per_second / maxi(_lunge_left, 1)
	if not is_on_floor():
		_lunge_left = 0
	return true


func _lock_target() -> Node3D:
	return _rig.lock_target if is_instance_valid(_rig.lock_target) else null


## With `toward`, only those within 60 degrees of it.
func _nearest_enemy(reach: float, toward := Vector3.ZERO) -> Node3D:
	var best: Node3D
	for other: Node3D in get_tree().get_nodes_in_group(&"combatant"):
		if other == self or other.is_queued_for_deletion():
			continue
		var fighter: Combatant = other.call(&"get_combatant")
		if not fighter or fighter.team == _combatant.team or fighter.is_defeated():
			continue
		var gap := other.global_position - global_position
		if toward and gap.normalized().dot(toward.normalized()) < 0.5:
			continue
		if gap.length() <= reach:
			reach = gap.length()
			best = other
	return best


func _can_guard() -> bool:
	return _state == &"move" and is_on_floor() and not _executor.busy() and _leap_hold < 0 and _heavy_hold < 0


func _update_guard() -> void:
	var pressed := _guard_fresh and _age[&"guard"] == 0 and _can_guard()
	if pressed:
		_guard_fresh = false
		_combatant.set_guard(false)
		_combatant.set_guard(true)
	_guard_up = _held[&"guard"] and _can_guard() and (_guard_up or pressed)
	_combatant.set_guard(_guard_up)


## When a strike, a roll or a fall ends, the guard rises for the next tick. A tap in the meantime gets the rest of its
## counter window, but no block.
func _raise_late_guard() -> void:
	if _can_guard() and (_guard_fresh or _held[&"guard"] and not _guard_up):
		_guard_up = _held[&"guard"]
		# A press during a stagger opens no counter, however soon the guard rises after it.
		_combatant.guard_next(_guard_up, _age[&"guard"] if _guard_fresh else LONG_AGO)
		_guard_fresh = false


func _begin_dodge() -> void:
	_executor.cancel()
	_drop_charges()
	_forget_presses()
	_combatant.start_dodge()
	_state = &"dodge"
	_clock = 0
	_chain_left = 0
	_lunge_left = 0
	_dodge_way = _wish.normalized() if _wish else -global_basis.z
	rotation.y = atan2(-_dodge_way.x, -_dodge_way.z)
	_model.act(&"dodge", float(DODGE_TICKS) / Engine.physics_ticks_per_second)
	Events.sfx.emit(&"dodge", global_position)


func _roll(delta: float) -> void:
	var speed := lerpf(13.0, 5.0, float(_clock) / DODGE_TICKS)
	velocity.x = _dodge_way.x * speed
	velocity.z = _dodge_way.z * speed
	_move(delta)
	_clock += 1
	if _clock >= DODGE_TICKS and _state == &"dodge":
		_state = &"move"


func _focus() -> void:
	var other := _recent(&"dodge", 0) or _recent(&"jump", 0) or _recent(&"attack_light", 0) or _recent(&"attack_heavy", 0)
	if not _held[&"focus"] or not is_on_floor() or other:
		_state = &"move"
		return
	_clock += 1
	if _clock >= FOCUS_TICKS:
		_state = &"move"
		_set_prana(prana - 1.0)
		_combatant.heal(_combatant.max_health * FOCUS_HEAL)
		Events.sfx.emit(&"heal", global_position)


# --- Jump, leap and plunge


func _decide_jump() -> void:
	if _recent(&"jump", JUMP_BUFFER) and _leap_hold < 0:
		if is_on_floor():
			_forget_presses()
			_leap_hold = 0
		elif _air <= COYOTE and not _jumped:
			_forget_presses()
			_launch(JUMP_HEIGHT)
			return
	if _leap_hold < 0:
		return
	# Off the edge with jump still down: he goes when the coyote time ends, the press is never lost.
	if _held[&"jump"] and _air < COYOTE:
		_leap_hold += 1
		if _leap_hold > TAP:
			Events.player_leap_charge.emit(_leap_charge())
			if _leap_hold == TAP + 1:
				Events.sfx.emit(&"leap_charge", global_position)
		return
	var charge := _leap_charge()
	var tapped := _leap_hold <= TAP
	_drop_charges()
	if tapped:
		_launch(JUMP_HEIGHT)
		return
	var height := lerpf(JUMP_HEIGHT, LEAP_HEIGHT[leap_level - 1], charge)
	var speed := lerpf(5.0, LEAP_REACH[leap_level - 1], charge) / (sqrt(2.0 * height / RISE_GRAVITY) + sqrt(2.0 * height / FALL_GRAVITY))
	rotation.y = _rig.yaw
	var way := -global_basis.z
	velocity = way * speed
	_launch(height)
	_leaping = true
	Events.sfx.emit(&"leap", global_position)


func _leap_charge() -> float:
	return minf(float(_leap_hold) / LEAP_FULL, 1.0)


func _launch(height: float) -> void:
	# Half a tick of gravity less, so that the steps add up to exactly this height.
	velocity.y = sqrt(2.0 * RISE_GRAVITY * height) - RISE_GRAVITY * 0.5 / Engine.physics_ticks_per_second
	_takeoff = true
	_jumped = true


func _dive(delta: float) -> void:
	_brake(delta)
	velocity.y = 0.0 if _clock < PLUNGE_HANG else -PLUNGE_SPEED
	_clock += 1
	_move(delta)


func _land(speed: float) -> void:
	var hard := speed > HARD_LANDING or _leaping
	_leaping = false
	if _state == &"plunge":
		_state = &"move"
		velocity = Vector3.ZERO
		_model.stop_act()
		_strike(SHOCK)
		Events.sfx.emit(&"gada_slam", global_position)
		Events.camera_shake.emit(0.8)
	elif hard:
		velocity.x *= 0.3
		velocity.z *= 0.3
		Events.sfx.emit(&"land_hard", global_position)
		Events.camera_shake.emit(0.35)
		if _state == &"move" and not _executor.busy():
			_model.act(&"land", 0.22)
	elif speed > 6.0:
		Events.sfx.emit(&"land_soft", global_position)


# --- Movement


func _steer(delta: float) -> void:
	var sprinting := false
	# In the tick of a jump the floor still counts as touched, but must not slow him.
	var grounded := is_on_floor() and not _takeoff
	if _executor.busy() and grounded:
		if _lunge_left > 0:
			_lunge_left -= 1
			velocity.x = _lunge.x
			velocity.z = _lunge.z
		else:
			_brake(delta)
		_sprinting = false
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var slow := _guard_up or _heavy_hold >= 0 or _leap_hold > TAP
	if grounded:
		sprinting = _wish and not slow and Input.is_action_pressed(&"sprint") and _breath_for_sprint()
		var speed := SPRINT if sprinting else WALK if slow or _wish.length() < 0.6 else RUN
		flat = flat.move_toward(_wish.normalized() * speed, (ACCEL if _wish else BRAKE) * delta)
	elif _wish:
		# He can bend his way through the air or brake, but gets no faster than he left the ground.
		flat = flat.move_toward(_wish.normalized() * maxf(flat.length(), RUN), AIR_ACCEL * delta)
	_sprinting = sprinting
	velocity.x = flat.x
	velocity.z = flat.z
	if not _executor.busy():
		_face(delta)


func _face(delta: float) -> void:
	var way := _wish
	if not _sprinting and not _leaping:
		var target := _lock_target()
		if not target and _combatant.is_guarding():
			target = _nearest_enemy(LUNGE_RANGE)
		if target:
			way = target.global_position - global_position
	if Vector2(way.x, way.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-TURN * delta))


func _breath_for_sprint() -> bool:
	if _winded and _combatant.stamina < REST_STAMINA:
		return false
	_winded = _nearest_enemy(FIGHT_RANGE) and not _combatant.spend_stamina(SPRINT_STAMINA / Engine.physics_ticks_per_second)
	return not _winded


func _brake(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, BRAKE * delta)
	velocity.x = flat.x
	velocity.z = flat.z


func _move(delta: float) -> void:
	var grounded := is_on_floor()
	if not grounded and not _takeoff:
		velocity.y = maxf(velocity.y - (RISE_GRAVITY if velocity.y > 0.0 else FALL_GRAVITY) * delta, -MAX_FALL)
	_takeoff = false
	_push = _push.move_toward(Vector3.ZERO, 14.0 * delta)
	velocity += _push
	if grounded and velocity.y <= 0.0:
		_step_up(delta)
	var fall := -velocity.y
	move_and_slide()
	if is_on_wall():
		_push = _push.slide(get_wall_normal())
		_push.y = 0.0
	velocity -= _push
	if is_on_floor() and not grounded:
		_land(fall)


## A capsule climbs only low edges by itself. Lift it when a step of up to 0.4 m with room above is in the way.
func _step_up(delta: float) -> void:
	var ahead := Vector3(velocity.x, 0.0, velocity.z) * delta
	var hit := KinematicCollision3D.new()
	if ahead.length() < 0.001 or not test_move(global_transform, ahead, hit) or _is_floor(hit.get_normal()):
		return
	var into := -hit.get_normal()
	into.y = 0.0
	into = into.normalized()
	if ahead.normalized().dot(into) < 0.3:
		return
	var top := _ray(global_position + into * (RADIUS + 0.13) + Vector3.UP * (STEP + 0.5), Vector3.DOWN * (STEP + 0.5), WORLD | CLIMB)
	if top.is_empty() or not _is_floor(top["normal"]):
		return
	var rise: float = top["position"].y - global_position.y
	if rise < 0.02 or rise > STEP + 0.01:
		return
	var way := into * 0.2
	var lifted := global_transform.translated(Vector3.UP * (rise + 0.02))
	if test_move(global_transform, Vector3.UP * (rise + 0.02)) or test_move(lifted, way):
		return
	lifted = lifted.translated(way)
	if test_move(lifted, Vector3.DOWN * (rise + 0.02), hit):
		global_position = lifted.origin + hit.get_travel()


func _is_floor(normal: Vector3) -> bool:
	return normal.y >= cos(floor_max_angle)


func _ray(from: Vector3, way: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way, mask))


# --- Climbing


func _decide_climb() -> void:
	if _no_cling > 0 or not _control:
		return
	var way := _wish.normalized() if _wish else -global_basis.z
	var reach := RADIUS + 0.35
	if is_on_floor():
		if not _wish or not is_on_wall() or get_wall_normal().dot(way) > -0.6:
			return
		reach = WALL_REACH
	elif _air <= 3:
		return  # A kerb or a teleport beside a cliff is not a jump at it.
	var hit := _cliff(global_position + Vector3.UP, way * reach)
	if hit.is_empty() or not _can_cling(hit["normal"]):
		return
	_wall = hit["normal"]
	_state = &"climb"
	_leaping = false
	_push = Vector3.ZERO
	floor_snap_length = 0.0
	_model.stop_act()


func _can_cling(normal: Vector3) -> bool:
	return not _is_floor(normal) and normal.y > -0.6


func _let_go(ticks: int) -> void:
	_state = &"move"
	_no_cling = ticks
	floor_snap_length = SNAP


func _climb(delta: float) -> void:
	var toward := Vector3(-_wall.x, 0.0, -_wall.z).normalized()
	if _recent(&"jump", 0):
		_forget_presses()
		_let_go(18)
		velocity = -toward * 7.0
		rotation.y = atan2(toward.x, toward.z)
		_launch(JUMP_HEIGHT * 0.7)
		_move(delta)
		return
	var hit := _wall_at(1.0, toward)
	var rising := _wish.dot(toward)
	if hit.is_empty() or (is_on_floor() and rising <= 0.0):
		_let_go(6)
		_move(delta)
		return
	_wall = _wall.lerp(hit["normal"], 0.4).normalized()
	var right := toward.cross(Vector3.UP)
	var side := _wish.dot(right)
	if absf(side) > 0.05:
		var beside := right * signf(side)
		var corner := _cliff(global_position + Vector3.UP, beside * (RADIUS + 0.2))
		if not corner.is_empty() and _can_cling(corner["normal"]):
			_wall = corner["normal"]
			side = 0.0
		elif _wall_at(1.0, toward, beside * 0.35).is_empty():
			side = 0.0
	if rising > 0.0:
		if _wall_at(1.75, toward).is_empty() and _find_ledge(toward, hit["position"]):
			return
		if _wall_at(1.15, toward).is_empty():
			rising = 0.0
	var up := Vector3.UP.slide(_wall).normalized()
	# The end of the capsule that is nearest to a leaning wall stays just off it.
	var near := global_position + Vector3.UP * (RADIUS if _wall.y > 0.0 else 2.0 - RADIUS)
	var gap: float = (near - hit["position"]).dot(_wall) - RADIUS - 0.03
	velocity = (right * side + up * rising) * CLIMB_SPEED - _wall * clampf(gap * 12.0, -2.0, 3.0)
	move_and_slide()
	rotation.y = lerp_angle(rotation.y, atan2(-toward.x, -toward.z), 1.0 - exp(-TURN * delta))


func _wall_at(height: float, toward: Vector3, offset := Vector3.ZERO) -> Dictionary:
	return _cliff(global_position + offset + Vector3.UP * height, toward * WALL_REACH)


## What he can climb that way, unless an ordinary wall stands before it.
func _cliff(from: Vector3, way: Vector3) -> Dictionary:
	var hit := _ray(from, way, CLIMB)
	# A little short of it, because a cliff may lie in the same plane as the ground around it.
	if hit and _ray(from, hit["position"] - from - way.normalized() * 0.05, WORLD):
		return {}
	return hit


## Starts the move over the top edge when there is ground behind it with room to stand.
func _find_ledge(toward: Vector3, wall: Vector3) -> bool:
	var above := Vector3(wall.x, global_position.y + 2.4, wall.z) + toward * 0.35
	var top := _ray(above, Vector3.DOWN * 1.9, WORLD | CLIMB)
	if top.is_empty() or not _is_floor(top["normal"]):
		return false
	# On a slope the round end of the capsule rests a little higher than the point below its middle.
	var target: Vector3 = top["position"] + Vector3.UP * (RADIUS / top["normal"].y - RADIUS + 0.03)
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = _body_shape.shape
	room.transform = Transform3D(Basis.IDENTITY, target + _body_shape.position)
	room.collision_mask = WORLD | CLIMB
	if not get_world_3d().direct_space_state.intersect_shape(room, 1).is_empty():
		return false
	_state = &"mantle"
	_clock = 0
	_mantle_from = global_position
	_mantle_to = target
	velocity = Vector3.ZERO
	return true


func _climb_over() -> void:
	_clock += 1
	var share := float(_clock) / MANTLE_TICKS
	var at := _mantle_from.lerp(_mantle_to, clampf(share * 2.0 - 1.0, 0.0, 1.0))
	at.y = lerpf(_mantle_from.y, _mantle_to.y, minf(share * 2.0, 1.0))
	global_position = at
	if _clock >= MANTLE_TICKS:
		_let_go(6)
		apply_floor_snap()


# --- Hits, kneeling, prana


func _on_staggered(seconds: float) -> void:
	_drop_charges()
	_guard_fresh = false
	_lunge_left = 0
	_chain_left = 0
	if _state in [&"climb", &"mantle"]:
		_let_go(30)
	_state = &"move"
	_model.act(&"hit", seconds)


func _on_pushed(away: Vector3) -> void:
	if _combatant.is_defeated():
		return
	_push += away
	if _state == &"climb":
		_let_go(30)


func _kneel() -> void:
	_clear()
	_clock = 0
	_sync_rig()
	Events.player_kneeling.emit()


func _rise() -> void:
	_combatant.revive()
	teleport(_checkpoint, _checkpoint_yaw)
	_sync_rig()
	Events.player_restored.emit(_checkpoint_id)


func _on_phase_changed(phase: StringName) -> void:
	if phase == &"active":
		Events.sfx.emit(&"swing_heavy" if _swing_heavy else &"swing_light", global_position)


func _on_landed(outcome: Dictionary) -> void:
	if outcome["result"] == &"hit":
		_set_prana(prana + PRANA_PER_HIT)
		Events.camera_shake.emit(0.4 if outcome["heavy"] else 0.15)


func _on_outcome(outcome: Dictionary) -> void:
	if outcome["target_id"] != get_instance_id():
		return
	if outcome["result"] == &"parried":
		_model.act(&"parry", 0.3)
		Events.camera_shake.emit(0.25)
	elif outcome["result"] == &"hit":
		_model.flash(Color(1.0, 0.45, 0.3), 0.15)
		Events.camera_shake.emit(0.5 if outcome["heavy"] else 0.3)


func _on_item_collected(item: StringName, amount: int) -> void:
	if item == &"ember_shard":
		ember_shards += amount
	elif FOOD.has(item):
		_combatant.heal(FOOD[item] * amount)


func _set_prana(value: float) -> void:
	prana = clampf(value, 0.0, MAX_PRANA)
	Events.player_prana.emit(prana, MAX_PRANA)


# --- What others see


func _show() -> void:
	var pose: StringName = &""
	match _state:
		&"kneel": pose = &"down"
		&"climb", &"mantle": pose = &"climb"
		&"focus": pose = &"pray"
		&"move": pose = &"guard" if _guard_up and _combatant.is_guarding() and not _model.acting() else &""
	if pose != _pose:
		_model.release(_pose)
		_pose = pose
		if pose:
			_model.hold(pose)
	_model.set_motion(Vector2(velocity.x, velocity.z).length(), is_on_floor() or _air <= COYOTE and not _jumped)
	_rig.set_motion(_sprinting, _leaping)


func _sync_rig() -> void:
	_rig.set_control(_control and _state != &"kneel")


## Finds the nearest thing to interact with, tells the interface and uses it.
func _look_around() -> void:
	var near: Node3D
	if _control and _state == &"move" and _combatant.can_act():
		var best := INF
		for found: Node3D in _reach.get_overlapping_areas() + _reach.get_overlapping_bodies():
			var node: Node = found
			while node and not node.is_in_group(&"interactable"):
				node = node.get_parent()
			if node is Node3D and not node.is_queued_for_deletion():
				var gap := global_position.distance_squared_to(node.global_position)
				if gap < best:
					best = gap
					near = node
	var now: Array = [near.get_instance_id(), near.get(&"interact_id"), near.get(&"prompt")] if near else []
	if now != _focused:
		var before := _focused
		_focused = now
		if before:
			Events.interact_blur.emit(before[1])
		if now:
			Events.interact_focus.emit(now[1], now[2])
	if is_instance_valid(near) and _recent(&"interact", 0) and not _executor.busy():
		_forget_presses()
		near.call(&"interact", self)
