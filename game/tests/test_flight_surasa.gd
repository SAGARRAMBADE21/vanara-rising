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
			for speed: float in [40.0, 95.0]:
				var label := " (%d fps, seed %d, %d m/s)" % [rate, seed_value, speed]
				var told := _pass(rate, seed_value, speed, 0.0)
				_check(told.size() == 1 and told[0].what == &"boosted" and told[0].values[0] > 0.0, "through the mouth gives speed" + label)
				told = _pass(rate, seed_value, speed, 11.0)
				_check(told.size() == 1 and told[0].what == &"boosted", "near the lips is still through" + label)
				told = _pass(rate, seed_value, speed, 16.0)
				_check(told.size() == 1 and told[0].what == &"struck" and told[0].values[0] <= 0.3, "against her head slows a little" + label)
				_check(_pass(rate, seed_value, speed, 24.0).is_empty(), "round her does nothing" + label)
	_look()
	await process_frame
	_finish("flight_surasa")


## Flies past her, `off` metres beside the middle of her mouth, towards the middle of the course.
func _pass(rate: int, seed_value: int, speed: float, off: float) -> Array:
	var ride = Ride.new(root, seed_value)
	var surasa = ride.part("Surasa")
	var frame: Transform3D = ride.course.frame_at(surasa._at)
	var mouth: Vector3 = frame.affine_inverse() * surasa.stand.origin
	_check(absf(mouth.x) + surasa.MOUTH < 45.0 and absf(mouth.y) + surasa.MOUTH < 28.0, "her mouth is within his reach")
	var state := {"there": false}
	var watch := func():
		if absf(ride.distance - surasa._at) < 5.0:
			state.there = surasa.visible and surasa.position.is_equal_approx(surasa.stand.origin)
	var place := Vector2(mouth.x - signf(mouth.x) * off, mouth.y)
	ride.fly(surasa._at - 300.0, surasa._at + 450.0, speed, rate, func(_d): return place, watch)
	_check(state.there, "she stands where the logic counts")
	_check(not surasa.visible, "gone when he is far")
	var told: Array = ride.log.filter(func(entry): return absf(entry.distance - surasa._at) < 60.0)
	ride.done()
	return told


func _look() -> void:
	var ride = Ride.new(root)
	var surasa = ride.part("Surasa")
	surasa._look.open(surasa.MOUTH)
	var head: MeshInstance3D = surasa._look.get_node("Head")
	var points: PackedVector3Array = head.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var least := INF
	var most := 0.0
	for p in points:
		least = minf(least, Vector2(p.x, p.y).length())
		most = maxf(most, Vector2(p.x, p.y).length())
	_check(most <= surasa.HEAD + 0.01, "her head is no wider than what strikes")
	_check(least > surasa.MOUTH - surasa.BODY, "the way through is really open")
	var neck: PackedVector3Array = surasa._look.get_node("Neck").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in neck:
		if p.y > -surasa.MOUTH + surasa.BODY:
			_check(false, "the neck is not in the way")
			break
	ride.done()
