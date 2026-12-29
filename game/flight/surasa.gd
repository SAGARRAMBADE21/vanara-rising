extends Node3D
## Surasa rises before him with an open mouth. Through the mouth and out behind it
## gives speed. Flying against her head slows a little, flying round her does nothing.

signal struck(slow: float, shake: float)
signal boosted(amount: float)

const Look := preload("res://flight/surasa_look.gd")
const BODY := 1.2
const WHERE := 0.54  # part of the section
const MOUTH := 13.0  # radius when open
const HEAD := 19.0
const LENGTH := 16.0  # from the lips to the way out
const DEPTH := 260.0  # how far below she comes from
const RISES := Vector2(350.0, 150.0)  # metres ahead: begins, stands
const SINKS := Vector2(60.0, 400.0)  # metres behind

var stand: Transform3D  # the middle of the lips; she looks along +Z, towards him

var _at: float
var _inside := false
var _met := false
var _look: Look


func setup(course: Object, random: RandomNumberGenerator) -> void:
	var span: Vector2 = course.section_range(&"mainaka")
	_at = lerpf(span.x, span.y, WHERE)
	var frame: Transform3D = course.frame_at(_at)
	var side := random.randf_range(12.0, 16.0) * (1.0 if random.randf() < 0.5 else -1.0)
	stand = frame.translated_local(Vector3(side, random.randf_range(-6.0, 6.0), 0.0))
	transform = stand
	_look = Look.new()
	_look.name = "Look"
	add_child(_look)
	_look.build(HEAD, LENGTH, DEPTH)
	visible = false


func step(_delta: float, distance: float, from: Vector3, to: Vector3) -> void:
	var ahead := _at - distance
	var shown := ahead < RISES.x and -ahead < SINKS.y
	if shown != visible:
		visible = shown
		reset_physics_interpolation()
	if not shown:
		return
	var risen := smoothstep(RISES.x, RISES.y, ahead) if ahead > 0.0 else 1.0 - smoothstep(SINKS.x, SINKS.y, -ahead)
	position = stand.origin + Vector3.DOWN * DEPTH * (1.0 - risen)
	# Wide open well before he arrives, shut once he is out.
	var gape := smoothstep(300.0, 120.0, ahead) if ahead > -LENGTH else 1.0 - smoothstep(LENGTH, LENGTH + 40.0, -ahead)
	_look.open(lerpf(4.0, MOUTH, gape))
	if absf(ahead) > 100.0:
		return
	var a := stand.affine_inverse() * from
	var b := stand.affine_inverse() * to
	if not _met and a.z > 0.0 and b.z <= 0.0:
		_met = true
		var through := a.lerp(b, a.z / (a.z - b.z))
		var off := Vector2(through.x, through.y).length()
		if off < MOUTH - BODY:
			_inside = true
		elif off < HEAD + BODY:
			struck.emit(0.25, 0.35)
	if _inside and b.z <= -LENGTH:
		_inside = false
		boosted.emit(20.0)
