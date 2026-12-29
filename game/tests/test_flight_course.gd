extends SceneTree
## The way of the flight: where it begins and ends, its sections, and that it has no kinks.

var checks := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	var course: RefCounted = load("res://flight/flight_course.gd").new()
	var length: float = course.length()
	_check(course.point_at(0.0).is_equal_approx(Vector3(486, 420, 700)), "starts above Mahendra")
	_check(is_equal_approx(course.point_at(length).z, 9000.0), "ends at the far shore")
	_check(length / 55.0 < 195.0, "in time at the lowest speed, %.0f m" % length)
	_check(length / 70.0 > 120.0 and length / 70.0 < 180.0, "two to three minutes at a calm speed")

	var sections: Array[StringName] = [&"storm", &"light", &"mainaka", &"vision", &"shore"]
	var from := 0.0
	for id in sections:
		var part: Vector2 = course.section_range(id)
		_check(part.x == from and part.y > part.x + 1000.0, "%s follows the one before" % id)
		_check(course.section_at(part.x) == id and course.section_at(part.y - 0.01) == id, "%s at both ends" % id)
		from = part.y
	_check(from == length, "the sections cover the whole way")
	_check(course.section_at(-5.0) == &"storm" and course.section_at(length + 5.0) == &"shore", "outside the way")
	_check(course.section_range(&"nowhere") == Vector2.ZERO, "an unknown section")

	var even := true
	var smooth := true
	var level := true
	var before: Transform3D = course.frame_at(0.0)
	for i in range(5, int(length), 5):
		var frame: Transform3D = course.frame_at(i)
		even = even and absf(before.origin.distance_to(frame.origin) - 5.0) < 0.05
		smooth = smooth and before.basis.z.angle_to(frame.basis.z) < deg_to_rad(1.2)
		level = level and absf(frame.basis.x.y) < 0.001 and frame.basis.y.y > 0.85 and frame.basis.is_conformal()
		before = frame
	_check(even, "a metre of distance is a metre of way")
	_check(smooth, "no kink")
	_check(level, "the frame stays upright")
	var end: Transform3D = course.frame_at(length)
	_check(course.point_at(length + 10.0).is_equal_approx(end.origin - end.basis.z * 10.0), "straight on after the end")
	if failed == 0:
		print("OK flight_course ", checks)
	quit(1 if failed else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)
