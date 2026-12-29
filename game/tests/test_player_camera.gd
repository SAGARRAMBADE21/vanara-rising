extends SceneTree


class Fighter extends CharacterBody3D:
	var combatant: Node

	func get_combatant() -> Node:
		return combatant


class ResetCounter extends Node3D:
	var count := 0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESET_PHYSICS_INTERPOLATION:
			count += 1


var player := Node3D.new()
var rig: Variant
var combatant_script: Script
var strike: Resource
var options: Dictionary
var events: Node
var locks: Array[Node3D] = []
var checks := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	events = root.get_node("Events")
	events.lock_changed.connect(func(target: Node3D) -> void: locks.append(target))
	# Change only this test process's options, never the settings file.
	var settings := root.get_node("Settings")
	settings._values = settings.DEFAULTS.duplicate()
	options = settings._values
	combatant_script = load("res://combat/combatant.gd")
	strike = load("res://combat/attack_def.gd").new()
	rig = load("res://actors/player/camera_rig.gd").new()
	player.add_child(rig)
	root.add_child(player)
	await physics_frame
	await physics_frame
	await _follow()
	await _walls()
	await _post()
	await _look()
	await _cinematic()
	await _along_wall()
	await _lock()
	await _switch_rate()
	await _near_wall()
	await _target_lifetime()
	await _effects()
	if failed == 0:
		print("OK player_camera ", checks)
	quit(1 if failed else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)


func _follow() -> void:
	var home := Vector3(0.6, 1.7, 4.6)
	_check(rig.global_position.is_equal_approx(home), "over right shoulder at rest")
	_check(rig.current and rig.is_physics_interpolated_and_enabled(), "active interpolated camera")
	player.rotation.y = 1.3
	for tick in 6:
		player.position += Vector3(0.1, 0.2, -0.3)
		await physics_frame
		_check(rig.global_position.is_equal_approx(player.position + home), "steady follow %d" % tick)
	player.position = Vector3.ZERO
	rig.reset(PI / 2.0)
	await physics_frame
	_check(rig.global_position.is_equal_approx(Vector3(4.6, 1.7, -0.6)), "teleport yaw")
	rig.reset(0.0)
	await physics_frame


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	wall.add_child(collider)
	wall.position = at
	root.add_child(wall)
	return wall


func _walls() -> void:
	var wall := _box(Vector3(0, 1.7, 2), Vector3(4, 4, 0.2))
	wall.collision_layer = 4
	await physics_frame
	await physics_frame
	_check(is_equal_approx(rig.global_position.z, 4.6), "ignore non-world geometry")
	wall.collision_layer = 1
	await physics_frame
	await physics_frame
	var close_z: float = rig.global_position.z
	_check(close_z > 1.4 and close_z <= 1.71, "sphere stops before wall")
	wall.free()
	await physics_frame
	await physics_frame
	_check(rig.global_position.z > close_z and rig.global_position.z < 4.6, "smooth return")
	for i in 35:
		await physics_frame
	_check(is_equal_approx(rig.global_position.z, 4.6), "fully recovered")
	var ceiling := _box(Vector3(0, 1.8, 0), Vector3(4, 0.2, 12))
	await physics_frame
	await physics_frame
	_check(rig.global_position.y <= 1.51, "clear an overhang touching the pivot")
	ceiling.free()
	var corner := _box(Vector3(-2, 1.7, 2.6), Vector3.ONE)
	await physics_frame
	await physics_frame
	rig.get_global_transform_interpolated()
	_mouse(Vector2(PI / 0.005, 0))
	await physics_frame
	var end := Vector3(-4.6, 1.7, 0.6)
	_check(rig.global_position.is_equal_approx(end), "clear arm after fast turn")
	_check(rig.get_global_transform_interpolated().origin.is_equal_approx(end), "skip blocked interpolation")
	corner.free()
	rig.reset(0.0)
	await physics_frame


func _mouse(motion: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.screen_relative = motion
	rig._unhandled_input(event)


func _post() -> void:
	var post := _box(Vector3(0.35, 1.7, 2.0), Vector3(0.18, 4, 0.2))
	await physics_frame
	await physics_frame
	var close: float = rig.position.z
	_check(close > 1.4 and close < 1.9, "off-center post obstructs the diagonal")
	post.free()
	await physics_frame
	await physics_frame
	_check(rig.position.z > close and rig.position.z < close + 0.4, "ease past cleared post")
	for i in 30:
		await physics_frame
	_check(is_equal_approx(rig.position.z, 4.6), "recover after post")


func _look() -> void:
	_mouse(Vector2(10, 10))
	_mouse(Vector2(10, 10))
	await physics_frame
	var turn: float = rig.yaw
	_check(turn < 0.0 and rig.rotation.x < 0.0, "mouse right and down")
	rig.reset(0.0)
	options.mouse_sensitivity = 2.0
	options.invert_y = true
	_mouse(Vector2(20, 20))
	await physics_frame
	_check(is_equal_approx(rig.yaw, 2 * turn) and rig.rotation.x > 0.0, "mouse sensitivity and invert")
	rig.reset(0.0)
	Input.action_press("look_up")
	await physics_frame
	var pitch: float = rig.rotation.x
	rig.reset(0.0)
	options.pad_sensitivity = 0.5
	options.invert_y = false
	await physics_frame
	Input.action_release("look_up")
	_check(pitch < 0.0 and is_equal_approx(rig.rotation.x, -pitch * 0.5), "stick sensitivity and invert")
	rig.reset(0.0)
	rig.set_control(false)
	Input.action_press("look_right")
	_mouse(Vector2(50, 30))
	await physics_frame
	Input.action_release("look_right")
	rig.set_control(true)
	await physics_frame
	_check(rig.rotation.is_zero_approx(), "no pending look after disabled control")


func _fighter(at: Vector3, layer := 4) -> Fighter:
	var actor := Fighter.new()
	actor.combatant = combatant_script.new()
	actor.combatant.team = &"rakshasa" if layer == 4 else &"vanara"
	actor.add_child(actor.combatant)
	actor.position = at
	actor.collision_layer = layer
	actor.add_to_group(&"combatant")
	root.add_child(actor)
	return actor


func _cinematic() -> void:
	var shot := Camera3D.new()
	root.add_child(shot)
	# The headless display always reports a visible mouse. Record mode requests.
	var modes: Array[int] = []
	rig._set_mouse_mode = func(mode: int) -> void: modes.append(mode)
	rig.set_control(true)
	_check(modes == [Input.MOUSE_MODE_CAPTURED], "initial mouse capture")
	shot.make_current()
	rig.set_control(false)
	await physics_frame
	_check(modes.back() == Input.MOUSE_MODE_VISIBLE, "release after cinematic takeover")
	rig.set_control(true)
	await physics_frame
	_check(modes.back() == Input.MOUSE_MODE_VISIBLE, "wait for gameplay camera")
	rig.make_current()
	await physics_frame
	_check(modes.back() == Input.MOUSE_MODE_CAPTURED, "recapture after camera restored")
	rig._set_mouse_mode = Input.set_mouse_mode
	shot.free()


func _along_wall() -> void:
	var wall := _box(Vector3(0.52, 1.7, 0), Vector3(0.2, 5, 60))
	var observer := ResetCounter.new()
	rig.add_child(observer)
	await physics_frame
	await physics_frame
	_check(rig.position.x <= 0.23 and rig.position.z > 4.5, "retain distance beside right wall")
	rig.reset_physics_interpolation()
	_check(observer.count > 0, "interpolation reset observer active")
	observer.count = 0
	for i in 30:
		player.position.z -= 0.45
		await physics_frame
	_check(observer.count == 0, "no interpolation resets moving parallel to a wall (%d)" % observer.count)
	observer.free()
	wall.free()
	await physics_frame
	await physics_frame
	_check(rig.position.x > 0.22 and rig.position.x < 0.6, "ease back to shoulder after side wall")
	player.position = Vector3.ZERO
	rig.reset(0.0)
	await physics_frame


func _toggle_lock() -> void:
	Input.action_press("lock_on")
	await physics_frame
	Input.action_release("lock_on")
	await physics_frame


func _lock() -> void:
	_fighter(Vector3(0, 0, -1), 8)
	_fighter(Vector3(0, 0, -2)).combatant.health = 0
	_fighter(Vector3(0, 0, 1))
	var center := _fighter(Vector3(0, 0, -5))
	var right := _fighter(Vector3(3, 0, -5))
	_fighter(Vector3(6, 0, -5))
	await _toggle_lock()
	_check(rig.lock_target == center and locks == [center], "acquire living enemy in front")
	var before: Quaternion = rig.quaternion
	Input.action_press("look_right")
	await physics_frame
	_check(rig.lock_target == right and before.angle_to(rig.quaternion) < 0.35, "switch eases into target")
	for i in 4:
		await physics_frame
	Input.action_release("look_right")
	_check(rig.lock_target == right and locks.size() == 2, "one switch per stick flick")
	await physics_frame
	_mouse(Vector2(-80, 0))
	await physics_frame
	_check(rig.lock_target == center, "mouse flick back")
	center.position = Vector3(-5, 2, 1)
	await physics_frame
	for actor in [player, center]:
		for height in [0.0, 2.1]:
			var point: Vector3 = actor.global_position + Vector3.UP * height
			_check(rig.is_position_in_frustum(point), "both fighters framed at %s" % point)
	center.free()
	await physics_frame
	_check(rig.lock_target == null and locks.back() == null, "removed target releases lock")
	rig.reset(0.0)
	await _toggle_lock()
	_check(rig.lock_target == right, "reacquire")
	await _toggle_lock()
	_check(rig.lock_target == null, "toggle off")
	await _toggle_lock()
	var blocker := _box(Vector3(1.5, 1, -2.5), Vector3.ONE)
	await physics_frame
	await physics_frame
	_check(rig.lock_target == right, "brief occlusion keeps lock")
	for i in 20:
		await physics_frame
	_check(rig.lock_target == null, "wall breaks lock")
	blocker.free()
	await physics_frame
	await _toggle_lock()
	_check(rig.lock_target == right, "lock after wall clears")
	rig.reset(0.0)
	_check(rig.lock_target == null and locks.back() == null, "reset clears lock and HUD target")
	await _toggle_lock()
	rig.set_control(false)
	_check(rig.lock_target == null and locks.back() == null, "disabled control clears lock")
	rig.set_control(true)
	rig.reset(0.0)
	for actor in get_nodes_in_group(&"combatant"):
		actor.free()
	await physics_frame


func _sweep_mouse(fps: int, speed: float, ticks: int) -> void:
	# Batch the motion per render frame and deliver it to the 60 Hz simulation.
	for tick in ticks:
		var frames := floori((tick + 1) * fps / 60.0) - floori(tick * fps / 60.0)
		for frame in frames:
			_mouse(Vector2(speed / fps, 0))
		await physics_frame


func _switch_rate() -> void:
	var center := _fighter(Vector3(0, 0, -5))
	var right := _fighter(Vector3(3, 0, -5))
	var far_right := _fighter(Vector3(6, 0, -5))
	options.mouse_sensitivity = 1.0
	for fps in [30, 60, 144]:
		rig.reset(0.0)
		await _toggle_lock()
		var before := locks.size()
		await _sweep_mouse(fps, 1200, 12)
		_check(rig.lock_target == right and locks.size() == before + 1, "one mouse flick at %d fps" % fps)
		await _sweep_mouse(fps, -1200, 12)
		_check(rig.lock_target == right, "ignore return stroke at %d fps" % fps)
		for i in 7:
			await physics_frame
		await _sweep_mouse(fps, -1200, 6)
		_check(rig.lock_target == center, "new gesture after rest at %d fps" % fps)
		rig.reset(0.0)
		await _toggle_lock()
		await _sweep_mouse(fps, 120, 30)
		_check(rig.lock_target == center, "ignore drift at %d fps" % fps)
		rig.reset(0.0)
		await _sweep_mouse(fps, 1200, 2)
		Input.action_press("lock_on")
		await _sweep_mouse(fps, 1200, 6)
		Input.action_release("lock_on")
		_check(rig.lock_target == center, "lock during mouse turn at %d fps" % fps)
		rig.reset(0.0)
		Input.action_press("look_right")
		await _toggle_lock()
		Input.action_release("look_right")
		_check(rig.lock_target == center, "lock with held stick at %d fps" % fps)
		await physics_frame
	rig.reset(0.0)
	await _toggle_lock()
	options.mouse_sensitivity = 0.25
	_mouse(Vector2(60, 0))
	await physics_frame
	_check(rig.lock_target == center, "low sensitivity rejects small flick")
	for i in 6:
		await physics_frame
	options.mouse_sensitivity = 2.0
	_mouse(Vector2(25, 0))
	await physics_frame
	_check(rig.lock_target == right, "high sensitivity accepts small flick")
	rig.reset(0.0)
	center.free()
	right.free()
	far_right.free()
	await physics_frame


func _near_wall() -> void:
	var foe := _fighter(Vector3(0, 0, -5))
	var wall := _box(Vector3(0, 2, 0.52), Vector3(10, 12, 0.2))
	await _toggle_lock()
	for i in 20:
		await physics_frame
	for actor in [player, foe]:
		for height in [0.0, 2.1]:
			var point: Vector3 = actor.global_position + Vector3.UP * height
			_check(rig.is_position_in_frustum(point), "back to wall frames %s" % point)
	_check(rig.position.z < 0.24, "locked view clears rear wall")
	var side := _box(Vector3(0.52, 2, 0), Vector3(0.2, 10, 20))
	for i in 34:
		await physics_frame
	for actor in [player, foe]:
		for height in [0.0, 2.1]:
			var point: Vector3 = actor.global_position + Vector3.UP * height
			_check(rig.is_position_in_frustum(point), "corner frames %s" % point)
	side.free()
	wall.free()
	foe.free()
	rig.reset(0.0)
	await physics_frame


func _target_lifetime() -> void:
	var attacker: Node = combatant_script.new()
	player.add_child(attacker)
	var foe := _fighter(Vector3(20, 0, -3))
	var start: Quaternion = rig.quaternion
	Input.action_press("lock_on")
	await physics_frame
	Input.action_release("lock_on")
	if not rig.lock_target:
		await physics_frame
	var turn := start.angle_to(rig.quaternion)
	_check(turn < 0.4, "acquisition eases into distant target (%.1f degrees)" % rad_to_deg(turn))
	for i in 20:
		await physics_frame
	_check(rig.lock_target == foe and rig.is_position_in_frustum(foe.position), "lock settles")
	start = rig.quaternion
	foe.combatant.receive({"attacker": attacker, "strike": strike, "damage": 100.0})
	await physics_frame
	_check(start.angle_to(rig.quaternion) < 0.05, "release eases into free view")
	_check(foe.combatant.is_defeated() and rig.lock_target == null and locks.back() == null,
		"defeated target releases")
	foe.combatant.revive()
	rig.reset(0.0)
	await _toggle_lock()
	_check(rig.lock_target == foe, "revived target eligible")
	foe.position.z = -25
	await physics_frame
	_check(rig.lock_target == null, "out-of-range target releases")
	foe.position.z = -3
	foe.combatant = null
	await _toggle_lock()
	_check(rig.lock_target == null, "ignore uninitialized combatant")
	foe.free()
	attacker.free()
	rig.reset(0.0)
	await physics_frame


func _effects() -> void:
	var normal: float = rig.fov
	rig.set_motion(true, false)
	await physics_frame
	_check(rig.fov > normal, "sprint FOV")
	rig.set_motion(false, false)
	await physics_frame
	_check(is_equal_approx(rig.fov, normal), "normal FOV")
	rig.set_motion(false, true)
	await physics_frame
	_check(rig.fov > normal, "leap FOV")
	options.reduced_motion = true
	rig.set_motion(true, true)
	for i in 3:
		await physics_frame
	_check(is_equal_approx(rig.fov, normal), "reduced motion")
	var rest: Transform3D = rig.global_transform
	events.camera_shake.emit(1.0)
	await physics_frame
	_check(not rig.global_basis.is_equal_approx(rest.basis) and rig.yaw == 0.0, "visual shake only")
	options.camera_shake = false
	events.camera_shake.emit(1.0)
	await physics_frame
	_check(rig.global_transform.is_equal_approx(rest), "disable shake immediately")
	options.camera_shake = true
	events.camera_shake.emit(1.0)
	for i in 25:
		await physics_frame
	_check(rig.global_transform.is_equal_approx(rest), "shake settles")
