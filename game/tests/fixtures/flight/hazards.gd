extends Node3D
## Hazards that a test can order about. Same signals and methods as flight_hazards.gd.

signal struck(slow: float, shake: float)
signal boosted(amount: float)
signal held(slow: float, pull: Vector2)
signal mainaka_touched()

var course: RefCounted
var cruel := false  # hits and holds him all the time, and pulls to one side and then to the other
var steps := 0
var actions: Array[StringName] = []
var cleared := 0
var gap := 0.0  # the largest hole between the movement of one tick and the next

var _last := Vector3.INF


func setup(way: RefCounted, _seed: int) -> void:
	course = way


func step(_delta: float, distance: float, from: Vector3, to: Vector3) -> void:
	steps += 1
	if _last != Vector3.INF:
		gap = maxf(gap, _last.distance_to(from))
	_last = to
	if cruel:
		held.emit(1.0, Vector2(500, -500) if int(distance / 400.0) % 2 else Vector2(-500, 500))
		if steps % 7 == 0:
			struck.emit(1.0, 1.0)


func player_action(id: StringName) -> void:
	actions.append(id)


func clear() -> void:
	cleared += 1
