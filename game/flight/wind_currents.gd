extends Node3D
## Streams of wind beside the way. He is faster for as long as he stays in one.

const Course := preload("res://flight/flight_course.gd")
const WindLook := preload("res://flight/looks/wind_look.gd")
const RADIUS := 11.0
const STEP := 25.0
## Start and end distance.
const STREAMS: Array[Vector2i] = [
	Vector2i(850, 1200), Vector2i(1750, 2150), Vector2i(3000, 3450), Vector2i(4150, 4600),
	Vector2i(6950, 7300), Vector2i(7850, 8250), Vector2i(9200, 9700),
]


func setup(course: Course) -> void:
	for stream in STREAMS:
		var line := PackedVector3Array()
		for at in range(stream.x, stream.y + 1, int(STEP)):
			var middle := middle_at(at)
			line.append(course.frame_at(at) * Vector3(middle.x, middle.y, 0.0))
		var look := WindLook.new()
		add_child(look)
		look.build(line, RADIUS)


func middle_at(distance: float) -> Vector2:
	return Vector2(-26.0 * sin(distance / 330.0), 14.0 * cos(distance / 240.0))


func carries(distance: float, offset: Vector2) -> bool:
	for stream in STREAMS:
		if distance >= stream.x and distance <= stream.y:
			return offset.distance_to(middle_at(distance)) <= RADIUS
	return false
