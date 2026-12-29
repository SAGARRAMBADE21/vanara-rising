extends Node3D
## Rings of light in chains. Flying through one gives speed.

signal passed(at: Vector3)

const Course := preload("res://flight/flight_course.gd")
const RingLook := preload("res://flight/looks/ring_look.gd")
const RADIUS := 9.0
const SPACING := 115.0
## Where each chain begins, and how many rings it has. None near Mainaka: his peak is the goal there.
const CHAINS: Array[Vector2i] = [
	Vector2i(450, 3), Vector2i(1300, 3), Vector2i(2450, 8), Vector2i(3550, 8),
	Vector2i(6450, 4), Vector2i(7350, 4), Vector2i(8500, 9),
]

var spots: Array[Vector3] = []  # x and y from the middle of the way, z the distance

var _places: Array[Transform3D] = []
var _next := 0
var _look := RingLook.new()


func setup(course: Course) -> void:
	for chain in CHAINS:
		for i in chain.y:
			var at := chain.x + i * SPACING
			var spot := Vector3(30.0 * sin(at / 260.0), 16.0 * sin(at / 170.0 + 1.0), at)
			spots.append(spot)
			var frame := course.frame_at(at)
			_places.append(Transform3D(frame.basis, frame * Vector3(spot.x, spot.y, 0.0)))
	add_child(_look)
	_look.build(_places, RADIUS)


func step(before: float, after: float, from: Vector2, to: Vector2) -> void:
	while _next < spots.size() and spots[_next].z <= after:
		var spot := spots[_next]
		var crossed := from.lerp(to, clampf(inverse_lerp(before, after, spot.z), 0.0, 1.0) if after > before else 1.0)
		if crossed.distance_to(Vector2(spot.x, spot.y)) <= RADIUS:
			_look.take(_next)
			passed.emit(_places[_next].origin)
		_next += 1
