extends Node3D
## Boulders the last rakshasas throw up from below, in the storm. A fixed pool of
## stones. Each is aimed once, near where he will be, so steering avoids it.
## A roll (dodge) lets it pass.

signal struck(slow: float, shake: float)

const Look := preload("res://flight/boulder_look.gd")
const COUNT := 6
const BODY := 1.2
const ROLL := 0.6  # seconds a dodge lasts against a stone
const RISE := 2.4  # seconds from the hand to his height
const LIFE := 5.0
const GRAVITY := 9.8
const SCATTER := 8.0

class Stone:
	var start: Vector3
	var velocity: Vector3
	var radius: float
	var turn: Vector3  # axis times radians per second
	var age := INF

	func flying() -> bool:
		return age < LIFE

	func place() -> Vector3:
		return start + velocity * age + Vector3.DOWN * (0.5 * GRAVITY * age * age)

var stones: Array[Stone] = []

var _course: Object
var _random: RandomNumberGenerator
var _span: Vector2
var _look: Look
var _wait := 1.0
var _roll := 0.0
var _speed := 70.0


func setup(course: Object, random: RandomNumberGenerator) -> void:
	_course = course
	_random = random
	_span = course.section_range(&"storm")
	for i in COUNT:
		stones.append(Stone.new())
	_look = Look.new()
	_look.name = "Look"
	add_child(_look)
	_look.build(COUNT)


func act(id: StringName) -> void:
	if id == &"dodge":
		_roll = ROLL


func step(delta: float, distance: float, from: Vector3, to: Vector3) -> void:
	_speed = lerpf(_speed, from.distance_to(to) / delta, minf(delta * 4.0, 1.0))
	for i in COUNT:
		var stone := stones[i]
		if not stone.flying():
			continue
		var before := stone.place()
		stone.age += delta
		var after := stone.place()
		# Both move during the tick, so look at his way as the stone sees it.
		var near := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from - before, to - after)
		if _roll <= 0.0 and near.length() < stone.radius + BODY:
			stone.age = INF
			_look.burst(i, after)
			Events.sfx.emit(&"boulder", after)
			struck.emit(0.35, 0.7)
		elif stone.flying():
			_look.show_stone(i, after, Basis(stone.turn.normalized(), stone.turn.length() * stone.age), stone.radius)
		else:
			_look.hide_stone(i)
	_roll -= delta
	_wait -= delta
	var goal := distance + _speed * RISE
	if _wait <= 0.0 and distance > _span.x and goal < _span.y:
		_wait = _random.randf_range(1.4, 2.4)
		_throw(distance, goal, to)


func _throw(distance: float, goal: float, to: Vector3) -> void:
	for i in COUNT:
		var stone := stones[i]
		if stone.flying():
			continue
		var off: Vector3 = _course.frame_at(distance).affine_inverse() * to
		var frame: Transform3D = _course.frame_at(goal)
		var angle := _random.randf() * TAU
		var miss := sqrt(_random.randf()) * SCATTER
		var target := frame * Vector3(off.x + cos(angle) * miss, off.y + sin(angle) * miss, 0.0)
		stone.start = frame * Vector3(_random.randf_range(-60.0, 60.0), 0.0, -_random.randf_range(20.0, 60.0))
		stone.start.y = target.y - _random.randf_range(80.0, 100.0)
		stone.velocity = (target - stone.start) / RISE + Vector3.UP * (0.5 * GRAVITY * RISE)
		stone.radius = _random.randf_range(2.0, 3.2)
		stone.turn = Vector3(_random.randf_range(-1.0, 1.0), 0.4, _random.randf_range(-1.0, 1.0)) * 3.0
		stone.age = 0.0
		_look.start_stone(i, stone.start, stone.radius)
		return
