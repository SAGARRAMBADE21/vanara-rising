extends SceneTree

const RATES := [30, 60, 144]

var checks := 0
var failures := 0
var Ride: GDScript


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _finish(title: String) -> void:
	if failures == 0:
		print("OK ", title, " ", checks)
	quit(int(failures > 0))


func _initialize() -> void:
	await process_frame
	Ride = load("res://tests/fixtures/flight/ride.gd")
	for rate: int in RATES:
		for seed_value in 4:
			_pass(rate, seed_value)
	_look()
	await process_frame
	_finish("flight_mainaka")


func _pass(rate: int, seed_value: int) -> void:
	var label := " (%d fps, seed %d)" % [rate, seed_value]
	var ride = Ride.new(root, seed_value)
	var mountain = ride.part("Mainaka")
	var span: Vector2 = ride.course.section_range(&"mainaka")
	var frame: Transform3D = ride.course.frame_at(mountain._at)
	var side: float = (frame.affine_inverse() * mountain.position).x
	var end: float = mountain._at + 700.0
	_check(mountain._at > span.x and mountain._at < lerpf(span.x, span.y, 0.4), "stands in the first part" + label)
	# Diving and climbing over it as hard as he can: the peak stays below him and does nothing else.
	var state := {"above": 0.0, "shown": false, "risen": -INF}
	var watch := func():
		if mountain.visible:
			state.shown = true
			state.above = maxf(state.above, mountain.position.y - ride.at.y)
			state.risen = maxf(state.risen, mountain.position.y)
	ride.fly(span.x - 700.0, end, 95.0, rate, func(d): return Vector2(side, sin(d * 0.012) * 28.0), watch)
	_check(state.shown and state.above <= 0.0, "never above him" + label)
	_check(state.risen > ride.course.point_at(mountain._at).y - 32.0, "rises to his height" + label)
	_check(not mountain.visible, "gone when he is far" + label)
	_check(ride.count(&"touched") <= 1, "at most one touch" + label)
	# Surasa comes later in the section, the storm long before it.
	var near: Array = ride.log.filter(func(entry): return absf(entry.distance - mountain._at) < 100.0)
	_check(near.all(func(entry): return entry.what == &"touched"), "it never slows him" + label)
	ride.done()

	for height: float in [-28.0, 0.0, 28.0]:
		ride = Ride.new(root, seed_value)
		ride.fly(span.x - 700.0, end, 70.0, rate, func(_d): return Vector2(side, height))
		_check(ride.count(&"touched") == 1, "over the peak is a touch, height %d%s" % [height, label])
		ride.done()
	ride = Ride.new(root, seed_value)
	ride.fly(span.x - 700.0, end, 70.0, rate, func(_d): return Vector2(-side, 0.0))
	_check(ride.count(&"touched") == 0, "past it is no touch" + label)
	ride.done()


func _look() -> void:
	var ride = Ride.new(root)
	var arrays: Array = ride.part("Mainaka").get_node("Look").mesh.surface_get_arrays(0)
	var top := -INF
	var up := true
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		top = maxf(top, arrays[Mesh.ARRAY_VERTEX][i].y)
		up = up and arrays[Mesh.ARRAY_NORMAL][i].y > -0.01
	_check(top <= 0.01, "nothing of the mountain is above its tip")
	_check(up, "its faces look outwards")
	ride.done()
