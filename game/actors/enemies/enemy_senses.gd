class_name EnemySenses
extends RefCounted
## What one enemy has seen and heard. Every actor's last known position is kept with its age and forgotten after MEMORY.

const MEMORY := 6.0
const LOOK_EVERY := 6
const GRACE := 0.4  # A pillar or a bush between the two is not yet out of sight.
const CLOSE := 5.0  # Once it is fighting, an enemy also notices what jumps over it or runs around it.
const HEARING := 14.0
const NOISE := 0  # The key of a place without a known actor.
const WALLS := 1 | 64

class Trace:
	var position: Vector3
	var age := 0.0
	var seen := false

var target: Node3D
var visible := false
var hold := false  # Stay with this target, however near another one comes.
var clear := false  # In sight at this very moment, without GRACE. Only then does an attack start.

var _enemy: Enemy
var _traces: Dictionary[int, Trace] = {}
var _until_look := 0


## Without a type, because a typed parameter refuses somebody who has been freed.
static func standing(body: Variant) -> bool:
	return is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion() and not body.get_combatant().is_defeated()


func _init(enemy: Enemy) -> void:
	_enemy = enemy
	_until_look = enemy.get_instance_id() % LOOK_EVERY


func update(delta: float) -> void:
	for id: int in _traces.keys():
		_traces[id].age += delta
		if _traces[id].age > MEMORY:
			_traces.erase(id)
	if visible and standing(target) and _sees(target):
		_keep(target.get_instance_id(), target.global_position, true)
	_until_look -= 1
	if _until_look <= 0:
		_until_look = LOOK_EVERY
		for body: Node3D in _enemy.get_tree().get_nodes_in_group(&"combatant"):
			if body != _enemy and standing(body) and body.get_combatant().team != _enemy.combatant.team and _sees(body):
				_keep(body.get_instance_id(), body.global_position, true)
	_choose()


## Something it felt or heard but doesn't see: an attacker, or NOISE.
func note(id: int, position: Vector3) -> void:
	if not (_traces.has(id) and _in_sight(_traces[id])):
		_keep(id, position, false)


func forget() -> void:
	_traces.clear()
	target = null
	visible = false
	clear = false


func has_lead() -> bool:
	return not _traces.is_empty()


## Where the target was last seen, which is where it is while in sight. Without a target, the freshest noise.
func lead() -> Vector3:
	if target:
		return _traces[target.get_instance_id()].position
	var freshest: Trace
	for trace: Trace in _traces.values():
		if not freshest or trace.age < freshest.age:
			freshest = trace
	return freshest.position if freshest else _enemy.global_position


func _keep(id: int, position: Vector3, seen: bool) -> void:
	var trace := Trace.new()
	trace.position = position
	trace.seen = seen
	_traces[id] = trace


func _in_sight(trace: Trace) -> bool:
	return trace.seen and trace.age < GRACE


func _choose() -> void:
	var held := target.get_instance_id() if hold and is_instance_valid(target) else NOISE
	target = null
	var nearest := INF
	for id: int in _traces.keys():
		if id == NOISE:
			continue
		var body := instance_from_id(id) as Node3D
		if not standing(body):
			_traces.erase(id)
			continue
		var distance := _enemy.global_position.distance_to(_traces[id].position)
		if body.is_in_group(&"player"):
			distance *= 0.7
		if id == held:
			distance = -1.0
		if distance < nearest:
			nearest = distance
			target = body
	visible = target != null and _in_sight(_traces[target.get_instance_id()])
	clear = visible and _traces[target.get_instance_id()].age == 0.0
	if visible:
		_traces.erase(NOISE)


func _sees(body: Node3D) -> bool:
	var eye := _enemy.eye()
	var there := Enemy.chest(body)
	var distance := eye.distance_to(there)
	if distance > _enemy.data.sight:
		return false
	if not (_enemy.brain.fighting() and distance < CLOSE):
		var flat := (there - eye) * Vector3(1.0, 0.0, 1.0)
		if flat.angle_to(_enemy.forward()) > deg_to_rad(_enemy.data.fov) * 0.5:
			return false
	return _enemy.clear_to(body)
