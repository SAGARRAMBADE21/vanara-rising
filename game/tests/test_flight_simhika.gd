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
		var label := " (%d fps)" % rate
		var ride := _pass(rate, 70.0, &"", 0.0)
		var held: Array = ride.log.filter(func(entry): return entry.what == &"held")
		var length := held.size() / float(rate)
		_check(absf(length - 2.5) < 0.1, "ends by itself after 2.5 s" + label)
		_check(held.all(func(entry): return entry.values[0] > 0.0 and entry.values[0] <= 0.35), "slows him" + label)
		_check(held.all(func(entry): return entry.values[1].y < 0.0 and entry.values[1].y >= -12.0), "draws him down" + label)
		_check(not ride.part("Simhika").visible, "gone afterwards" + label)
		ride.done()
		for id: StringName in [&"dodge", &"jump"]:
			ride = _pass(rate, 70.0, id, 0.5)
			length = ride.count(&"held") / float(rate)
			_check(length > 0.4 and length < 0.6, "%s breaks it%s" % [id, label])
			ride.done()
		ride = _pass(rate, 70.0, &"sprint", 0.5)
		_check(absf(ride.count(&"held") / float(rate) - 2.5) < 0.1, "nothing else breaks it" + label)
		ride.done()
		# An action before the grip does not count, or she would never hold anyone.
		ride = _pass(rate, 70.0, &"dodge", -0.5)
		_check(absf(ride.count(&"held") / float(rate) - 2.5) < 0.1, "too early breaks nothing" + label)
		ride.done()
		ride = _pass(rate, 5.0, &"", 0.0)
		_check(absf(ride.count(&"held") / float(rate) - 2.5) < 0.1, "ends even if he hardly moves" + label)
		ride.done()
	await process_frame
	_finish("flight_simhika")


## Past the place where she waits, with one action `when` seconds after the grip begins.
func _pass(rate: int, speed: float, id: StringName, when: float) -> RefCounted:
	var ride = Ride.new(root)
	var simhika = ride.part("Simhika")
	var state := {"acted": id.is_empty(), "warned": false}
	var watch := func():
		if ride.distance < simhika._at and simhika.visible:
			state.warned = true
		if not state.acted and ride.distance >= simhika._at + speed * when:
			state.acted = true
			ride.hazards.player_action(id)
	ride.fly(simhika._at - speed * 2.0, simhika._at + speed * 6.0, speed, rate, func(_d): return Vector2.ZERO, watch)
	_check(state.warned, "her shadow is seen first")
	return ride
