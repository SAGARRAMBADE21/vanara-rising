extends Node3D
## A flock that joins him in the light, keeps beside him for a while and turns away before Mainaka.

const Course := preload("res://flight/flight_course.gd")
const GeeseLook := preload("res://flight/looks/geese_look.gd")
const COUNT := 13
const SPREAD := Vector3(2.6, 0.5, 2.2)
const SHY := 5.0  # they give way when he comes closer than this

var _course: Course
var _stay := Vector2.ZERO  # distance at which they come and go
var _lead := Vector2(14.0, 3.0)
var _aside: Array[Vector2] = []
var _look := GeeseLook.new()


func setup(course: Course) -> void:
	_course = course
	var light := course.section_range(&"light")
	_stay = Vector2(light.x + 250.0, light.y - 150.0)
	_aside.resize(COUNT)
	add_child(_look)
	_look.build(COUNT)
	hide()


func step(delta: float, distance: float, offset: Vector2) -> void:
	visible = distance > _stay.x and distance < _stay.y
	if not visible:
		return
	# They come from far on the left and leave up to the right.
	var coming := 1.0 - smoothstep(_stay.x, _stay.x + 350.0, distance)
	var going := smoothstep(_stay.y - 350.0, _stay.y, distance)
	var away := Vector3(-260.0 * coming + 240.0 * going, 40.0 * coming + 110.0 * going, 90.0 * coming - 160.0 * going)
	_lead = _lead.lerp(offset + Vector2(-9.0 if offset.x > 0.0 else 9.0, 2.5), 1.0 - exp(-0.7 * delta))
	var places: Array[Transform3D] = []
	for i in COUNT:
		var row := (i + 1) / 2
		var side := -1.0 if i % 2 else 1.0
		var sway := Vector2(sin(distance * 0.021 + i * 1.7), sin(distance * 0.027 + i * 2.3)) * 0.7
		var spot := _lead + Vector2(side * row * SPREAD.x, -row * SPREAD.y) + sway
		var behind := row * SPREAD.z - 16.0
		var gap := Vector3(spot.x - offset.x, spot.y - offset.y, behind)
		var push := Vector2(gap.x, gap.y).normalized() * maxf(SHY - gap.length(), 0.0)
		_aside[i] = _aside[i].lerp(push, 1.0 - exp(-4.0 * delta))
		spot += _aside[i]
		var frame := _course.frame_at(distance - behind)
		places.append(Transform3D(frame.basis, frame * (Vector3(spot.x, spot.y, 0.0) + away)))
	_look.place(places)
