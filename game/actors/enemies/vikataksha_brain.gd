class_name VikatakshaBrain
extends BossBrain
## The general. First he sends two raiders forward, then he fights with the storm, boulders and his own weight.

const BOULDER := preload("res://actors/enemies/boulder.tscn")

var raiders: Array[Enemy] = []

var _called := false
var _boulder: Node3D


func tick(delta: float) -> void:
	if not _called and phase == 1 and _free() and not _phase_due() and _enemy.senses.visible:
		_roar(_send_raiders)
	super(delta)
	_enemy.senses.hold = _attack.get("throws", false)


func go(next: State) -> void:
	super(next)
	if state == State.DEFEATED:
		_enemy.senses.hold = false
		if is_instance_valid(_boulder):
			_boulder.queue_free()
		for raider: Variant in raiders:
			if is_instance_valid(raider):
				raider.fall()
		raiders.clear()


func left() -> void:
	super()
	for raider: Variant in raiders:
		if is_instance_valid(raider):
			raider.queue_free()


func _send_raiders() -> void:
	_called = true
	for kind: String in _enemy.data.get("sends", []):
		var side := -1.0 if raiders.is_empty() else 1.0
		var raider: Enemy = load("res://actors/enemies/enemy.tscn").instantiate()
		raider.kind = StringName(kind)
		raider.encounter_id = _enemy.encounter_id
		raider.reward = false
		var place := _enemy.footing(_enemy.global_basis.x * side * 2.5 - _enemy.forward())
		_enemy.get_parent().add_child(raider)
		raider.global_position = place
		raider.rotation.y = _enemy.rotation.y
		raider.reset_physics_interpolation()
		raider.senses.note(EnemySenses.NOISE, _enemy.senses.lead())
		raiders.append(raider)


func _change_phase() -> void:
	super()
	Events.mood_requested.emit(&"storm", 2.0)
	Events.sfx.emit(&"thunder", _enemy.global_position)


## A boulder flies at the player only.
func _opens(attack: Dictionary) -> bool:
	return super(attack) and (not attack.get("throws", false) or _can_hit(_enemy.senses.target))


func _can_hit(target: Node3D) -> bool:
	return target != null and target.is_in_group(&"player")


func _strike() -> void:
	super()
	var target := _enemy.senses.target as CharacterBody3D
	if not _attack.get("throws", false) or not _can_hit(target) or not _enemy.senses.clear:
		return
	var hand := _enemy.model.bone_position(&"hand_r")
	_boulder = BOULDER.instantiate()
	_enemy.get_parent().add_child(_boulder)
	_boulder.global_position = hand if _enemy.ray(_enemy.eye(), hand, EnemySenses.WALLS).is_empty() else _enemy.eye()
	_boulder.launch(_enemy, target)
	Events.sfx.emit(&"boulder", hand)
