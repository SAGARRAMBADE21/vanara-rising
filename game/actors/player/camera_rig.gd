class_name CameraRig
extends Camera3D
## Direct child of the player. Movement and leaps use yaw, independent of shake.

const ARM := Vector3(0.6, 0.0, 4.6)
const HEIGHT := 1.7
const BASE_FOV := 70.0
const LOCK_RANGE := 24.0
const PITCH_LIMIT := deg_to_rad(75.0)

var yaw := 0.0
var lock_target: Node3D

var _pitch := 0.0
var _enabled := true
## The lock button was down when control came back: it has to be let go first.
var _lock_muted := false
var _mouse := Vector2.ZERO
var _stick_ready := true
var _swipe := 0.0
var _swipe_idle := 0.0
var _switched := false
var _hidden_time := 0.0
var _was_current := false
var _set_mouse_mode := Input.set_mouse_mode
var _fast := false
var _shake := 0.0
var _phase := 0.0
var _extension := 1.0
var _shoulder := ARM.x
var _diagonal := 1.0
var _aligning := false
var _aim := Quaternion.IDENTITY
var _snap := true
var _probe := PhysicsShapeQueryParameters3D.new()
@onready var _player := get_parent() as Node3D


func _ready() -> void:
	# Sample both bodies after movement, then let Godot interpolate the whole pose.
	process_physics_priority = 100
	top_level = true
	current = true
	near = 0.05
	var sphere := SphereShape3D.new()
	sphere.radius = 0.2
	_probe.shape = sphere
	_probe.collision_mask = 1
	Events.camera_shake.connect(_on_shake)
	reset(_player.global_rotation.y)
	set_control(_enabled)


func _exit_tree() -> void:
	if _was_current and _enabled:
		_set_mouse_mode.call(Input.MOUSE_MODE_VISIBLE)
	_set_lock(null)


func reset(direction: float) -> void:
	_set_lock(null)
	yaw = direction
	_pitch = 0.0
	_mouse = Vector2.ZERO
	_stick_ready = true
	_swipe_idle = 1.0
	_shake = 0.0
	_fast = false
	fov = BASE_FOV
	_extension = 1.0
	_shoulder = ARM.x
	_diagonal = 1.0
	_aim = Quaternion.IDENTITY
	_snap = true


func set_control(enabled: bool) -> void:
	_enabled = enabled
	_mouse = Vector2.ZERO
	if is_inside_tree():
		_sync_mouse()
	_lock_muted = Input.is_action_pressed("lock_on") or Input.is_action_just_pressed("lock_on")
	if not enabled:
		_set_lock(null)
		_fast = false


func _sync_mouse() -> void:
	_was_current = current
	var capture := current and _enabled
	_set_mouse_mode.call(Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE)


func set_motion(sprinting: bool, leaping: bool) -> void:
	_fast = sprinting or leaping


func _unhandled_input(event: InputEvent) -> void:
	if _enabled and current and event is InputEventMouseMotion:
		_mouse += event.screen_relative


func _physics_process(delta: float) -> void:
	if current != _was_current:
		_sync_mouse()
	if not Input.is_action_pressed("lock_on") and not Input.is_action_just_pressed("lock_on"):
		_lock_muted = false
	if _enabled and current:
		_look(delta)
	_mouse = Vector2.ZERO
	if Settings.get_value("reduced_motion"):
		fov = BASE_FOV
	else:
		fov = move_toward(fov, BASE_FOV + (6.0 if _fast else 0.0), delta * 30.0)
	var orbit := Basis.from_euler(Vector3(_pitch, yaw, 0.0))
	var space := get_world_3d().direct_space_state
	var eye := _camera_position(space, orbit, delta)
	if lock_target:
		var to_player := eye.direction_to(_player.global_position + Vector3.UP)
		var to_enemy := eye.direction_to(lock_target.global_position + Vector3.UP)
		var framed := Basis.looking_at(to_player + to_enemy)
		if _aligning:
			var from := global_basis.get_rotation_quaternion()
			var to := framed.get_rotation_quaternion()
			var angle := from.angle_to(to)
			var step := 14.0 * delta
			_aligning = angle > step
			if _aligning:
				framed = Basis(from.slerp(to, step / angle))
		_aim = (orbit.inverse() * framed).get_rotation_quaternion()
	else:
		_aim = _aim.slerp(Quaternion.IDENTITY, 1.0 - exp(-18.0 * delta)).normalized()
	# Two clear arm positions can still interpolate through a corner on a fast turn.
	var travel := eye - global_position
	if not _snap and travel.length_squared() > 0.04:
		_snap = _sweep(space, global_position, travel) < 1.0
	global_transform = Transform3D(orbit * Basis(_aim) * _shake_basis(delta), eye)
	if _snap:
		reset_physics_interpolation()
		_snap = false


func _camera_position(space: PhysicsDirectSpaceState3D, orbit: Basis, delta: float) -> Vector3:
	# Start inside the player's capsule. A low overhang can obstruct the pivot.
	var chest := _player.global_position + Vector3.UP
	var pivot := _player.global_position + Vector3.UP * HEIGHT
	pivot = chest.lerp(pivot, _sweep(space, chest, pivot - chest))
	var offset := orbit.z * ARM.z
	var limit := _sweep(space, pivot, offset)
	_extension = minf(limit, move_toward(_extension, 1.0, delta * 2.0))
	var back := offset * _extension
	# Slide along a rear wall to frame both fighters. A side wall only takes
	# away the shoulder offset, leaving the full depth of the arm available.
	var desired := maxf(ARM.x, 3.2 - back.length()) if lock_target else ARM.x
	if lock_target and back.length() < 1.6:
		var right := _sweep(space, pivot + back, orbit.x * desired)
		if right < 0.7 and _sweep(space, pivot + back, -orbit.x * desired) > right:
			desired = -desired
	_shoulder = move_toward(_shoulder, desired, delta * 8.0)
	var side := orbit.x * _shoulder
	_shoulder *= _sweep(space, pivot + back, side)
	var arm := back + orbit.x * _shoulder
	var clear := _sweep(space, pivot, arm)
	_diagonal = minf(clear, move_toward(_diagonal, 1.0, delta * 2.0))
	return pivot + arm * _diagonal


func _sweep(space: PhysicsDirectSpaceState3D, start: Vector3, motion: Vector3) -> float:
	_probe.transform = Transform3D(Basis.IDENTITY, start)
	_probe.motion = motion
	return space.cast_motion(_probe)[0]


func _look(delta: float) -> void:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	var mouse := _mouse * float(Settings.get_value("mouse_sensitivity"))
	if _swipe_idle >= 0.08:
		_swipe = 0.0
		_switched = false
	_swipe_idle = _swipe_idle + delta if mouse.x == 0.0 else 0.0
	if Input.is_action_just_pressed("lock_on") and not _lock_muted:
		_set_lock(null if lock_target else _pick(0))
		# Turning into a lock is not a request to switch away from it.
		_stick_ready = absf(stick.x) < 0.25
		_switched = _swipe_idle < 0.08
	elif lock_target:
		if not _eligible(lock_target):
			_set_lock(null)
		else:
			_hidden_time = _hidden_time + delta if _blocked(lock_target) else 0.0
			if _hidden_time >= 0.25:
				_set_lock(null)
	if lock_target:
		var side := _flick(stick.x, mouse.x, delta)
		if side:
			var next := _pick(side)
			if next:
				_set_lock(next)
		var toward := lock_target.global_position - _player.global_position
		var flat := Vector2(toward.x, toward.z).length()
		var weight := 1.0 - exp(-14.0 * delta)
		if flat > 0.01:
			yaw = lerp_angle(yaw, atan2(-toward.x, -toward.z), weight)
		_pitch = lerpf(_pitch, clampf(atan2(toward.y, flat) - 0.18, -0.85, 0.08), weight)
		return
	var motion := mouse * 0.0025
	motion += stick * (delta * 3.0 * float(Settings.get_value("pad_sensitivity")))
	yaw = wrapf(yaw - motion.x, -PI, PI)
	var vertical := motion.y if Settings.get_value("invert_y") else -motion.y
	_pitch = clampf(_pitch + vertical, -PITCH_LIMIT, PITCH_LIMIT)


func _flick(stick: float, mouse: float, delta: float) -> int:
	if absf(stick) < 0.25:
		_stick_ready = true
	elif _stick_ready and absf(stick) > 0.7:
		_stick_ready = false
		return 1 if stick > 0.0 else -1
	# Decay old movement so slow drift cannot build into a flick. Only a
	# pause re-arms the mouse, even if the gesture reverses direction.
	_swipe = _swipe * exp(-16.0 * delta) + mouse
	if not _switched and absf(_swipe) >= 40.0:
		_switched = true
		return 1 if _swipe > 0.0 else -1
	return 0


func _eligible(body: Node3D) -> bool:
	if not body is CharacterBody3D or body == _player or body.is_queued_for_deletion():
		return false
	if not body.get_collision_layer_value(3):
		return false
	var combatant: Node = body.get_combatant()
	return is_instance_valid(combatant) and combatant.health > 0 \
		and _player.global_position.distance_squared_to(body.global_position) <= LOCK_RANGE * LOCK_RANGE


func _blocked(body: Node3D) -> bool:
	var start := _player.global_position + Vector3.UP
	var end := body.global_position + Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(start, end, 1)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _pick(side: int) -> Node3D:
	var best: Node3D
	var score := INF
	var view := Basis(Vector3.UP, yaw)
	if lock_target:
		var toward := lock_target.global_position - _player.global_position
		view = Basis(Vector3.UP, atan2(-toward.x, -toward.z))
	for body in get_tree().get_nodes_in_group(&"combatant"):
		if body == lock_target or not _eligible(body) or _blocked(body):
			continue
		var local: Vector3 = view.inverse() * (body.global_position - _player.global_position)
		var angle := atan2(local.x, -local.z)
		if local.z >= 0.0 or (side != 0 and angle * side <= 0.0):
			continue
		var cost := absf(angle) + local.length() * 0.025
		if cost < score:
			score = cost
			best = body
	return best


func _set_lock(target: Node3D) -> void:
	if target == lock_target:
		return
	if lock_target:
		lock_target.tree_exiting.disconnect(_set_lock.bind(null))
	lock_target = target
	_aligning = target != null
	_hidden_time = 0.0
	if target:
		target.tree_exiting.connect(_set_lock.bind(null))
	else:
		_swipe = 0.0
		_switched = false
	Events.lock_changed.emit(target)


func _on_shake(strength: float) -> void:
	if Settings.get_value("camera_shake"):
		_shake = clampf(_shake + strength, 0.0, 1.0)


func _shake_basis(delta: float) -> Basis:
	if not Settings.get_value("camera_shake"):
		_shake = 0.0
	if _shake == 0.0:
		return Basis.IDENTITY
	_phase += delta * 83.0
	var kick := Vector3(sin(_phase), cos(_phase * 0.8), 0.0) * _shake * 0.02
	_shake = move_toward(_shake, 0.0, delta * 3.0)
	return Basis.from_euler(kick)
