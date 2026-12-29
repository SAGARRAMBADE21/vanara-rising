extends RefCounted
## Takes a point along the course past the hazards, tick by tick, and notes what they tell.

var course: Object
var hazards: Node3D
var log: Array[Dictionary] = []
var time := 0.0
var distance := 0.0
var at := Vector3.ZERO


func _init(under: Node, seed_value := 1) -> void:
	course = load("res://tests/fixtures/flight/course.gd").new()
	hazards = load("res://flight/flight_hazards.gd").new()
	under.add_child(hazards)
	hazards.setup(course, seed_value)
	hazards.struck.connect(func(slow, shake): _note(&"struck", [slow, shake]))
	hazards.boosted.connect(func(amount): _note(&"boosted", [amount]))
	hazards.held.connect(func(slow, pull): _note(&"held", [slow, pull]))
	hazards.mainaka_touched.connect(func(): _note(&"touched", []))


func _note(what: StringName, values: Array) -> void:
	log.append({"what": what, "values": values, "time": time, "distance": distance, "at": at})


func count(what: StringName) -> int:
	return log.filter(func(entry): return entry.what == what).size()


func part(title: String) -> Node3D:
	return hazards.get_node(title)


## `steer` gives the place beside the course (x, y) for a distance; `each` runs before every tick.
func fly(first: float, last: float, speed: float, rate: int, steer: Callable, each := Callable()) -> void:
	distance = first
	at = _place(steer)
	while distance < last:
		if each.is_valid():
			each.call()
		var from := at
		distance += speed / rate
		time += 1.0 / rate
		at = _place(steer)
		hazards.step(1.0 / rate, distance, from, at)


func _place(steer: Callable) -> Vector3:
	var off: Vector2 = steer.call(distance)
	return course.frame_at(distance) * Vector3(off.x, off.y, 0.0)


func done() -> void:
	hazards.free()
