extends Node3D
## Mainaka, the mountain that rises from the sea to offer him rest. A friend: its
## peak comes up to just below his height and never above it, so it can't be in his
## way. Flying against the peak is the tap.

signal touched

const Look := preload("res://flight/mainaka_look.gd")
const WHERE := 0.24  # part of the section
const SIDE := 18.0  # beside the middle of the course, so that he has to go to it
const REACH := 11.0
const UNDER := 2.0  # the peak stays this far below him
const TOUCH := 6.0
const RISES := Vector2(650.0, 120.0)  # metres ahead: begins, stands
const SINKS := Vector2(80.0, 600.0)  # metres behind
const FOLLOW := 20.0  # m/s

var _at: float
var _sea: float
var _meet: float
var _touched := false
var _look: Look


func setup(course: Object, random: RandomNumberGenerator) -> void:
	var span: Vector2 = course.section_range(&"mainaka")
	_at = lerpf(span.x, span.y, WHERE)
	var frame: Transform3D = course.frame_at(_at)
	position = frame.origin + frame.basis.x * (SIDE if random.randf() < 0.5 else -SIDE)
	_meet = position.y
	_sea = -10.0
	position.y = _sea
	_look = Look.new()
	_look.name = "Look"
	add_child(_look)
	_look.build()
	visible = false


func step(delta: float, distance: float, from: Vector3, to: Vector3) -> void:
	var ahead := _at - distance
	var shown := ahead < RISES.x and -ahead < SINKS.y
	if shown != visible:
		visible = shown
		reset_physics_interpolation()
	if not shown:
		return
	_meet = move_toward(_meet, to.y - UNDER, FOLLOW * delta)
	var risen := smoothstep(RISES.x, RISES.y, ahead) if ahead > 0.0 else 1.0 - smoothstep(SINKS.x, SINKS.y, -ahead)
	position.y = minf(lerpf(_sea, _meet, risen), to.y - UNDER)
	if _touched or to.y - position.y > TOUCH:
		return
	var peak := Vector2(position.x, position.z)
	var near := Geometry2D.get_closest_point_to_segment(peak, Vector2(from.x, from.z), Vector2(to.x, to.z))
	if near.distance_to(peak) < REACH:
		_touched = true
		_look.greet()
		touched.emit()
