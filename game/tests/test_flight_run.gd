extends SceneTree
## He always arrives: with no input, in every corner, with random input and with cruel hazards, at 30, 60 and 144 frames a second.

const RATES: Array[int] = [30, 60, 144]
const CORNERS := {"up right": Vector2(1, 1), "up left": Vector2(-1, 1), "down right": Vector2(1, -1), "down left": Vector2(-1, -1)}

var events: Node
var player: Node3D
var done := 0
var checks := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	events = root.get_node("Events")
	# Never the settings file of whoever runs this.
	root.get_node("Settings")._values = root.get_node("Settings").DEFAULTS.duplicate()
	events.story_event.connect(func(id: StringName) -> void: done += int(id == &"flight_done"))
	player = load("res://tests/fixtures/flight/player.gd").new()
	root.add_child(player)
	# Everything that is loaded once and kept is loaded now.
	await _run("warm up", 60, func(_t: float) -> Array: return [Vector2.ZERO, false], false)
	var nodes := get_node_count()
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var calm: Array[float] = []
	for rate in RATES:
		calm.append(await _run("no input at %d" % rate, rate, func(_t: float) -> Array: return [Vector2.ZERO, false], false))
		for corner: String in CORNERS:
			var steer: Vector2 = CORNERS[corner]
			await _run("%s at %d" % [corner, rate], rate, func(_t: float) -> Array: return [steer, true], false)
		var random := RandomNumberGenerator.new()
		random.seed = rate
		var now := [Vector2.ZERO, false]
		await _run("random at %d" % rate, rate, func(_t: float) -> Array:
			if random.randf() < 0.05:
				now[0] = Vector2(random.randf_range(-1, 1), random.randf_range(-1, 1))
				now[1] = random.randf() < 0.5
			return now, false, random)
		await _run("cruel at %d" % rate, rate, func(_t: float) -> Array: return [Vector2.ZERO, false], true)
	_check(calm.max() - calm.min() < 0.5, "the same flight at every rate: %s" % [calm])
	_check(calm[0] > 120.0 and calm[0] < 180.0, "two to three minutes: %.1f s" % calm[0])
	_check(get_node_count() == nodes, "no node is left behind: %d, then %d" % [nodes, get_node_count()])
	_check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == orphans, "no orphan is left behind")
	if failed == 0:
		print("OK flight_run ", checks)
	quit(1 if failed else 0)


## Flies the whole way by hand, faster than real time. `input` answers [steer, diving].
func _run(label: String, rate: int, input: Callable, cruel: bool, random: RandomNumberGenerator = null) -> float:
	done = 0
	var flight: Node3D = load("res://flight/flight.gd").new()
	flight.set_physics_process(false)
	var hazards: Node3D = load("res://tests/fixtures/flight/hazards.gd").new()
	hazards.cruel = cruel
	flight.hazards = hazards
	var finishes := [0]
	flight.finished.connect(func() -> void: finishes[0] += 1)
	root.add_child(flight)
	player.global_position = Vector3(480, 197, 606)
	flight.begin(player)
	var room: Vector2 = load("res://flight/flight_course.gd").ROOM + Vector2.ONE * 0.01
	var body: Node3D = flight.get_node("Body")
	var delta := 1.0 / rate
	var time := 0.0
	var inside := true
	var paced := true
	var reached := Vector2.ZERO
	while finishes[0] == 0 and time < 201.0:
		time += delta
		if random and random.randf() < 0.02:
			flight.roll()
		if random and random.randf() < 0.02:
			flight.burst()
		var now: Array = input.call(time)
		var before: float = flight.distance
		flight.step(delta, now[0], now[1])
		var local: Vector3 = flight.course.frame_at(flight.distance).affine_inverse() * body.global_position
		inside = inside and absf(local.x) <= room.x and absf(local.y) <= room.y and absf(local.z) < 0.05
		reached = reached.max(Vector2(absf(local.x), absf(local.y)))
		var pace: float = (flight.distance - before) / delta
		paced = paced and pace < 95.1 and (pace > 54.9 or flight.distance >= flight.course.length())
	_check(finishes[0] == 1 and done == 1 and time < 200.0, "%s: arrives once, %.1f s" % [label, time])
	_check(inside, "%s: stays in the corridor" % label)
	_check(paced, "%s: 55 to 95 m/s" % label)
	if label.get_slice(" at ", 0) in CORNERS:
		_check(reached.x > 44.9 and reached.y > 27.9, "%s: reaches the corner" % label)
	_check(hazards.cleared == 1 and hazards.gap < 0.001, "%s: the hazards see every metre and are cleared" % label)
	flight.step(delta, Vector2.ZERO, false)
	_check(done == 1, "%s: nothing after the end" % label)
	# ch7_end is not open here, because no quest runs. He is given back at once.
	_check(player.control and player.visible and player.process_mode == Node.PROCESS_MODE_INHERIT, "%s: the player is free" % label)
	_check(player.global_position.is_equal_approx(Vector3(480, 197, 606)), "%s: the player stands on the peak" % label)
	await process_frame
	await process_frame
	_check(not is_instance_valid(flight), "%s: the flight is gone" % label)
	return time


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)
