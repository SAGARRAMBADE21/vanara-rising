extends SceneTree
## The camera of the flight: behind and a little below, wider at speed, calm with `reduced_motion`, never without him in view.

const RIGHT := Vector2(45, 28)

var course: RefCounted
var camera: Camera3D
var options: Dictionary
var events: Node
var checks := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	events = root.get_node("Events")
	var settings := root.get_node("Settings")
	settings._values = settings.DEFAULTS.duplicate()
	options = settings._values
	root.size = Vector2i(1920, 1080)
	course = load("res://flight/flight_course.gd").new()
	camera = load("res://flight/flight_camera.gd").new()
	root.add_child(camera)
	camera.make_current()
	_behind()
	_view()
	_speed()
	_shake()
	if failed == 0:
		print("OK flight_camera ", checks)
	quit(1 if failed else 0)


func _place(at: float) -> Transform3D:
	var frame: Transform3D = course.frame_at(at)
	camera.place(frame)
	return frame


func _behind() -> void:
	var frame := _place(1000.0)
	var eye := frame.affine_inverse() * camera.global_position
	_check(eye.z > 6.0 and eye.z < 16.0, "behind him")
	_check(eye.y < -0.5 and eye.y > -4.0, "a little below")
	_check((-camera.global_basis.z).dot(-frame.basis.z) > 0.98, "looks along the way")
	_check(camera.far >= 6000.0, "sees the horizon")


## He crosses the whole corridor at full speed and stays in the picture, at every rate.
func _view() -> void:
	for rate: int in [30, 60, 144]:
		var frame := _place(2500.0)
		var at := 2500.0
		var offset := Vector2.ZERO
		var seen := true
		var steady := true
		for i in rate * 12:
			var goal := RIGHT if (i / (rate * 3)) % 2 else -RIGHT
			offset = offset.move_toward(goal, 48.0 / rate)
			at += 95.0 / rate
			frame = course.frame_at(at)
			var before := camera.global_position
			camera.follow(1.0 / rate, frame, offset, 1.0)
			steady = steady and (i == 0 or before.distance_to(camera.global_position) < 140.0 / rate)
			var body := frame * Vector3(offset.x, offset.y, 0.0)
			var spot := camera.unproject_position(body) / Vector2(root.size)
			seen = seen and not camera.is_position_behind(body) and Rect2(0.12, 0.12, 0.76, 0.76).has_point(spot)
		_check(seen, "always in the picture at %d" % rate)
		_check(steady, "no jump of the camera at %d" % rate)


func _speed() -> void:
	var frame := _place(1000.0)
	var narrow := camera.fov
	for i in 240:
		camera.follow(1.0 / 60.0, frame, Vector2.ZERO, 1.0)
	_check(camera.fov > narrow + 12.0 and camera.fov < 100.0, "wider at speed")
	options["reduced_motion"] = true
	camera.follow(1.0 / 60.0, frame, Vector2(8, 0), 1.0)
	_check(camera.fov == narrow, "not with reduced_motion")
	_check(absf(camera.global_basis.x.y) < 0.02, "and no bank")
	options["reduced_motion"] = false
	_place(1000.0)
	camera.follow(1.0 / 60.0, frame, Vector2(8, 0), 1.0)
	_check(camera.global_basis.x.y < -0.02, "leans into the turn")


func _shake() -> void:
	var frame := _place(1000.0)
	camera.follow(1.0 / 60.0, frame, Vector2.ZERO, 0.0)
	var still := camera.global_basis
	events.camera_shake.emit(0.8)
	camera.follow(1.0 / 60.0, frame, Vector2.ZERO, 0.0)
	_check(not camera.global_basis.is_equal_approx(still), "a blow shakes")
	for i in 60:
		camera.follow(1.0 / 60.0, frame, Vector2.ZERO, 0.0)
	_check(camera.global_basis.is_equal_approx(still), "and it ends")
	options["camera_shake"] = false
	events.camera_shake.emit(0.8)
	camera.follow(1.0 / 60.0, frame, Vector2.ZERO, 0.0)
	_check(camera.global_basis.is_equal_approx(still), "not when it is switched off")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)
