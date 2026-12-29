extends Node3D
## The dark towers of cloud in the storm. Flying into one shakes and slows;
## a burst (jump) just before it goes straight through and gives speed.

signal struck(slow: float, shake: float)
signal boosted(amount: float)

const Look := preload("res://flight/cloud_tower_look.gd")
const BODY := 1.2
const BURST := 0.7  # seconds a jump lasts against a tower
const FOOT := 160.0  # how far below the course a tower begins

class Tower:
	var at: Vector3  # on the axis, at the height of the course
	var radius: float
	var top: float  # height above `at`
	var met := false

var towers: Array[Tower] = []

var _burst := 0.0


func setup(course: Object, random: RandomNumberGenerator) -> void:
	var span: Vector2 = course.section_range(&"storm")
	var distance := span.x + 200.0
	while distance < span.y - 60.0:
		var side := random.randf_range(-42.0, 42.0)
		_raise(course.frame_at(distance), side, random)
		if random.randf() < 0.4:  # a second one, with a wide way between them
			_raise(course.frame_at(distance), side - signf(side) * random.randf_range(44.0, 56.0), random)
		distance += random.randf_range(100.0, 160.0)
	var look := Look.new()
	look.name = "Look"
	add_child(look)
	look.build(towers, FOOT, random)


func _raise(frame: Transform3D, side: float, random: RandomNumberGenerator) -> void:
	var tower := Tower.new()
	tower.at = frame.origin + frame.basis.x * side
	tower.radius = random.randf_range(7.0, 13.0)
	# Most stand higher than he can fly, some can be flown over.
	tower.top = random.randf_range(-8.0, 8.0) if random.randf() < 0.3 else random.randf_range(45.0, 70.0)
	towers.append(tower)


func act(id: StringName) -> void:
	if id == &"jump":
		_burst = BURST


func step(delta: float, _distance: float, from: Vector3, to: Vector3) -> void:
	for tower in towers:
		if tower.met or to.y > tower.at.y + tower.top + BODY:
			continue
		var axis := Vector2(tower.at.x, tower.at.z)
		var near := Geometry2D.get_closest_point_to_segment(axis, Vector2(from.x, from.z), Vector2(to.x, to.z))
		if near.distance_to(axis) > tower.radius + BODY:
			continue
		tower.met = true
		if _burst > 0.0:
			boosted.emit(12.0)
		else:
			Events.sfx.emit(&"thunder", to)
			struck.emit(0.3, 0.5)
	_burst -= delta
