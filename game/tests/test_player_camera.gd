extends SceneTree


class Fighter extends CharacterBody3D:
	var health := 100.0

	func get_combatant() -> Fighter:
		return self


var player := Node3D.new()
var rig: Variant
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
	rig = load("res://actors/player/camera_rig.gd").new()
	player.add_child(rig)
	root.add_child(player)
	await physics_frame
	await physics_frame
	await _follow()
	await _walls()
	await _look()
	await _lock()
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
	actor.position = at
	actor.collision_layer = layer
	actor.add_to_group(&"combatant")
	root.add_child(actor)
	return actor


func _toggle_lock() -> void:
	Input.action_press("lock_on")
	await physics_frame
	Input.action_release("lock_on")
	await physics_frame


func _lock() -> void:
	_fighter(Vector3(0, 0, -1), 8)
	_fighter(Vector3(0, 0, -2)).health = 0
	_fighter(Vector3(0, 0, 1))
	var center := _fighter(Vector3(0, 0, -5))
	var right := _fighter(Vector3(3, 0, -5))
	_fighter(Vector3(6, 0, -5))
	await _toggle_lock()
	_check(rig.lock_target == center and locks == [center], "acquire living enemy in front")
	Input.action_press("look_right")
	for i in 5:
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
	_check(rig.lock_target == null, "wall breaks lock")
	blocker.free()
	await physics_frame
	await _toggle_lock()
	_check(rig.lock_target == right, "lock after wall clears")
	rig.set_control(false)
	_check(rig.lock_target == null and locks.back() == null, "disabled control clears lock")
	rig.set_control(true)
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
