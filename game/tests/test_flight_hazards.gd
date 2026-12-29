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


func _still(_distance: float) -> Vector2:
	return Vector2.ZERO


func _initialize() -> void:
	await process_frame
	Ride = load("res://tests/fixtures/flight/ride.gd")
	var before := root.get_child_count()
	_towers()
	_boulders()
	_whole_way()
	await _clearing()
	await process_frame
	_check(root.get_child_count() == before, "no node left under the root")
	_finish("flight_hazards")


## Straight through the axis of a tower, along the world's Z, past the logic of the towers only.
func _through(towers: Node3D, tower: Object, side: float, up: float, jump: bool) -> Array:
	var told := []
	var on_struck := func(slow, shake): told.append([&"struck", slow, shake])
	var on_boosted := func(amount): told.append([&"boosted", amount])
	towers.struck.connect(on_struck)
	towers.boosted.connect(on_boosted)
	tower.met = false
	if jump:
		towers.act(&"jump")
	var at: Vector3 = tower.at + Vector3(side, up, -20.0)
	for tick in 25:
		var next := at + Vector3(0, 0, 1.6)
		towers.step(1.0 / 60.0, 0.0, at, next)
		at = next
	towers.struck.disconnect(on_struck)
	towers.boosted.disconnect(on_boosted)
	towers.step(2.0, 0.0, Vector3.ZERO, Vector3.ZERO)  # lets the jump run out
	return told


func _towers() -> void:
	var ride = Ride.new(root)
	var towers = ride.part("CloudTower")
	var storm: Vector2 = ride.course.section_range(&"storm")
	_check(towers.towers.size() >= 8, "the storm has towers")
	for tower in towers.towers:
		_check(tower.at.z > ride.course.point_at(storm.x).z and tower.at.z < ride.course.point_at(storm.y).z, "tower in the storm")
	var tower = towers.towers[0]
	tower.top = 50.0
	var told := _through(towers, tower, 0.0, 0.0, false)
	_check(told.size() == 1 and told[0][0] == &"struck" and told[0][1] > 0.0 and told[0][1] < 1.0, "a tower strikes once")
	told = _through(towers, tower, 0.0, 0.0, true)
	_check(told.size() == 1 and told[0][0] == &"boosted" and told[0][1] > 0.0, "a jump goes through and gives speed")
	_check(_through(towers, tower, tower.radius + 2.0, 0.0, false).is_empty(), "beside a tower nothing happens")
	tower.top = -5.0
	_check(_through(towers, tower, 0.0, 0.0, false).is_empty(), "a low tower can be flown over")
	_check(_through(towers, tower, 0.0, -8.0, false).size() == 1, "a low tower strikes below its top")
	ride.done()


func _boulders() -> void:
	var ride = Ride.new(root)
	var boulders = ride.part("Boulder")
	var told := []
	boulders.struck.connect(func(slow, _shake): told.append(slow))
	var stone = boulders.stones[0]
	# A stone straight against him, both fast, so that they pass each other within a tick or two.
	for roll: bool in [false, true]:
		told.clear()
		boulders._wait = 1000.0
		stone.start = Vector3(0, 0, 40)
		stone.velocity = Vector3(0, 0, -200)
		stone.radius = 2.0
		stone.turn = Vector3.ONE
		stone.age = 0.0
		if roll:
			boulders.act(&"dodge")
		var at := Vector3.ZERO
		for tick in 20:
			boulders.step(1.0 / 60.0, 0.0, at, at + Vector3(0, 0, 1.6))
			at.z += 1.6
		_check(told.size() == int(not roll), "a roll lets the stone pass" if roll else "no stone slips through between two ticks")
	ride.done()

	for rate: int in RATES:
		ride = Ride.new(root, 5)
		boulders = ride.part("Boulder")
		var nodes: int = boulders.find_children("*", "", true, false).size()
		var seen := {"thrown": 0, "most": 0, "ages": []}
		seen.ages.resize(boulders.COUNT)
		seen.ages.fill(INF)
		var watch := func():
			var flying := 0
			for i in boulders.COUNT:
				var age: float = boulders.stones[i].age
				flying += int(boulders.stones[i].flying())
				seen.thrown += int(age < seen.ages[i])
				seen.ages[i] = age
			seen.most = maxi(seen.most, flying)
		var storm: Vector2 = ride.course.section_range(&"storm")
		ride.fly(0.0, storm.y + 800.0, 70.0, rate, _still, watch)
		_check(seen.thrown >= 8, "stones are thrown at %d fps" % rate)
		_check(seen.most <= boulders.COUNT and boulders.stones.size() == boulders.COUNT, "the pool does not grow")
		_check(boulders.find_children("*", "", true, false).size() == nodes, "no node per stone")
		_check(boulders.stones.all(func(s): return not s.flying()), "no stone flies on after the storm")
		ride.done()


func _whole_way() -> void:
	for rate: int in RATES:
		for seed_value in 6:
			var ride = Ride.new(root, seed_value)
			var random := RandomNumberGenerator.new()
			random.seed = seed_value
			var turns := [random.randf_range(0.002, 0.01), random.randf_range(0.002, 0.01)]
			var steer := func(d: float) -> Vector2: return Vector2(sin(d * turns[0]) * 45.0, cos(d * turns[1]) * 28.0)
			var act := func():
				if random.randf() < 1.0 / rate:
					ride.hazards.player_action(&"dodge" if random.randf() < 0.5 else &"jump")
			ride.fly(0.0, ride.course.length(), 95.0, rate, steer if seed_value else _still, act if seed_value else Callable())
			var last := -INF
			var spaced := true
			var sound := true
			for entry: Dictionary in ride.log:
				if entry.what == &"struck":
					spaced = spaced and entry.time - last > 1.4
					last = entry.time
				if entry.what in [&"struck", &"held"]:
					sound = sound and entry.values[0] >= 0.0 and entry.values[0] <= 0.5
			_check(spaced, "knocks never follow at once")
			_check(sound, "no knock takes more than half the speed")
			_check(ride.count(&"struck") <= 20, "few knocks")
			var quiet: Vector2 = ride.course.section_range(&"vision")
			_check(ride.log.all(func(entry): return entry.distance < quiet.x), "vision and shore are quiet")
			ride.done()
	var first := _knocks(3)
	_check(not first.is_empty() and first == _knocks(3), "one seed, one flight")
	_check(first != _knocks(4), "another seed, another flight")


func _knocks(seed_value: int) -> Array:
	var ride = Ride.new(root, seed_value)
	ride.fly(0.0, ride.course.length(), 75.0, 60, func(d): return Vector2(sin(d * 0.004) * 30.0, 0.0))
	var places: Array = ride.log.map(func(entry): return [entry.what, entry.distance])
	ride.done()
	return places


func _clearing() -> void:
	var ride = Ride.new(root)
	_check(ride.hazards.get_child_count() == 5, "five parts")
	ride.hazards.setup(ride.course, 2)
	_check(ride.hazards.get_child_count() == 5, "a second setup replaces the first")
	ride.fly(0.0, 700.0, 70.0, 60, _still)
	ride.hazards.clear()
	_check(ride.hazards.get_child_count() == 0, "clear leaves no node behind")
	ride.hazards.step(1.0 / 60.0, 800.0, Vector3.ZERO, Vector3.ONE)
	ride.hazards.player_action(&"jump")
	await process_frame
	# From inside one of its own signals, in the middle of a step.
	ride.hazards.setup(ride.course, 1)
	ride.hazards.held.connect(func(_slow, _pull): ride.hazards.clear())
	var span: Vector2 = ride.course.section_range(&"mainaka")
	ride.log.clear()
	ride.fly(span.x, span.y, 70.0, 60, _still)
	_check(ride.count(&"held") == 1 and ride.hazards.get_child_count() == 0, "clear during a signal")
	await process_frame
	ride.done()
	await process_frame
	var orphans := Node.get_orphan_node_ids()
	_check(orphans.is_empty(), "no orphan nodes")
