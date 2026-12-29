class_name AttackDirector
extends Node
## Lets at most two enemies attack at once and gives the others a side of their own to circle on.

const GROUP := &"attack_director"
const MOST := 2
const GRANT := 4.0
const SIDES := 8
const DRIFT := 0.12

class Place:
	var target_id: int
	var index: int

var _left: Dictionary[int, float] = {}  # enemy id -> seconds its permission still lasts
var _sides: Dictionary[int, Place] = {}
var _turned := 0.0


static func of(node: Node) -> AttackDirector:
	var tree := node.get_tree()
	var found := tree.get_first_node_in_group(GROUP) as AttackDirector
	if not found:
		found = AttackDirector.new()
		found.name = "AttackDirector"
		found.add_to_group(GROUP)
		(tree.current_scene if tree.current_scene else tree.root).add_child(found)
	return found


func request(enemy: Enemy) -> bool:
	if holds(enemy):
		return true
	_prune()
	if _left.size() >= MOST:
		return false
	# A pack bites one at a time, the others draw the eye.
	if enemy.data.get("pack", false):
		for id in _left:
			if enemy.pack_mate(instance_from_id(id) as Enemy):
				return false
	_left[enemy.get_instance_id()] = GRANT
	return true


## Makes a permission last long enough for the attack that is about to start.
func extend(enemy: Enemy, seconds: float) -> void:
	if holds(enemy):
		_left[enemy.get_instance_id()] = seconds


func release(enemy: Enemy) -> void:
	_left.erase(enemy.get_instance_id())


func holds(enemy: Enemy) -> bool:
	return _left.has(enemy.get_instance_id())


func attackers() -> int:
	_prune()
	return _left.size()


## The direction from the target to this enemy's own side: the least crowded one, then the nearest.
func side(enemy: Enemy, target: Node3D) -> Vector3:
	var id := enemy.get_instance_id()
	var target_id := target.get_instance_id()
	if not _sides.has(id) or _sides[id].target_id != target_id:
		_sides.erase(id)
		var crowd: Array[int] = []
		crowd.resize(SIDES)
		for taken: Place in _sides.values():
			if taken.target_id == target_id:
				crowd[taken.index] += 1
		var least: int = crowd.min()
		var away := enemy.global_position - target.global_position
		var best := Place.new()
		best.target_id = target_id
		best.index = crowd.find(least)
		for index in SIDES:
			if crowd[index] == least and away.dot(_direction(index)) > away.dot(_direction(best.index)):
				best.index = index
		_sides[id] = best
	return _direction(_sides[id].index)


func leave_side(enemy: Enemy) -> void:
	_sides.erase(enemy.get_instance_id())


func _physics_process(delta: float) -> void:
	_turned = fposmod(_turned + DRIFT * delta, TAU)
	for id: int in _left.keys():
		_left[id] -= delta
		if _left[id] <= 0.0:
			_left.erase(id)


func _direction(index: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, _turned + index * TAU / SIDES)


func _prune() -> void:
	for id: int in _left.keys():
		if not is_instance_id_valid(id):
			_left.erase(id)
