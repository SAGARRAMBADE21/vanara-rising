extends Node3D
## Simhika, who catches him by his shadow. It gathers below him first, then holds:
## slower and drawn down, until a dodge or a jump breaks it or it ends by itself.

signal held(slow: float, pull: Vector2)

const Look := preload("res://flight/simhika_look.gd")
const WHERE := 0.78  # part of the section
const WARNING := 180.0  # metres in which the shadow gathers
const HOLD := 2.5  # seconds at most
const GRIP := 0.3  # seconds until the grip is full
const SLOW := 0.35
const FLOOR := 58.0  # the shadow lies this far below the course, on the clouds
const PULL := Vector2(0.0, -12.0)

var _at: float
var _end: float
var _floor: float
var _time := 0.0  # held so far
var _over := false
var _reach := 0.0
var _look: Look


func setup(course: Object, _random: RandomNumberGenerator) -> void:
	var span: Vector2 = course.section_range(&"mainaka")
	_at = lerpf(span.x, span.y, WHERE)
	_end = span.y
	_floor = course.point_at(_at).y - FLOOR
	_look = Look.new()
	_look.name = "Look"
	add_child(_look)
	_look.build()
	visible = false


func act(id: StringName) -> void:
	if _time > 0.0 and id in [&"dodge", &"jump"]:
		_over = true


func step(delta: float, distance: float, _from: Vector3, to: Vector3) -> void:
	var near := distance > _at - WARNING and not _over
	_reach = move_toward(_reach, 0.0 if not near else (1.0 if distance >= _at else 0.35), delta * 2.0)
	var shown := near or _reach > 0.0
	position = to
	if shown != visible:
		visible = shown
		reset_physics_interpolation()
	_look.reach(_reach, maxf(to.y - _floor, 1.0))
	if _over or distance < _at:
		return
	_time += delta
	if _time > HOLD or distance > _end:
		_over = true
		return
	var grip := minf(_time / GRIP, 1.0)
	held.emit(SLOW * grip, PULL * grip)
