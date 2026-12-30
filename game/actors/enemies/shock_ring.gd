class_name ShockRing
extends Node3D
## A shock that runs outwards along the ground, once past everybody. Whoever is in the air when it comes is spared.

const START := 2.5  # Closer in, the blow itself lands.
const BAND := 0.6
const JUMP := 0.35  # Metres above the ground that are enough.
const STEP := 2.5  # On another level it does not arrive.

var source: Enemy
var wave: Dictionary  # radius, speed, damage, poise, knockback

var _reach := START
var _tick := 0
var _passed: Dictionary[int, bool] = {}
var _strike := AttackDef.new()
var _mesh := MeshInstance3D.new()


func _ready() -> void:
	_strike.id = &"ground_shock"
	_strike.damage = wave.damage
	_strike.poise = wave.poise
	_strike.knockback = wave.knockback
	_strike.heavy = true
	_strike.parryable = false
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 1.0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.72, 0.35, 0.6)
	ring.material = material
	_mesh.mesh = ring
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.position.y = 0.15
	_mesh.scale = Vector3(START, 1.0, START)
	add_child(_mesh)


func _physics_process(delta: float) -> void:
	if not _alive() or _reach >= wave.radius:
		queue_free()
		return
	_tick += 1
	_reach = minf(wave.radius, _reach + wave.speed * delta)
	_mesh.scale = Vector3(_reach, 1.0, _reach)
	for body: Node3D in get_tree().get_nodes_in_group(&"combatant"):
		if _passed.has(body.get_instance_id()) or body.get_combatant().team == source.combatant.team or not _touches(body):
			continue
		_passed[body.get_instance_id()] = true
		_hit(body)
		if not _alive():  # That blow made the player kneel.
			return


func _alive() -> bool:
	if is_queued_for_deletion() or not is_instance_valid(source) or not source.is_inside_tree():
		return false
	return not source.is_queued_for_deletion() and source.brain.state not in EnemyBrain.OVER


func _touches(body: Node3D) -> bool:
	var way := body.global_position - global_position
	var distance := Vector2(way.x, way.z).length()
	if distance > _reach or distance < maxf(_reach - BAND, START) or absf(way.y) > STEP:
		return false
	var feet := body.global_position
	var ground := source.ray(feet + Vector3.UP * 0.2, feet + Vector3.DOWN * JUMP, EnemySenses.WALLS)
	if ground.is_empty() or feet.y - ground.position.y > JUMP - 0.005:
		return false
	return source.ray(global_position + Vector3.UP, Enemy.chest(body), EnemySenses.WALLS).is_empty()


func _hit(body: Node3D) -> void:
	var target: Combatant = body.get_combatant()
	var hit := {"attacker": source.combatant, "strike": _strike, "damage": _strike.damage, "position": body.global_position}
	var outcome := {
		"attacker_id": source.get_instance_id(), "target_id": body.get_instance_id(), "strike": _strike.id, "tick": _tick,
		"position": body.global_position, "surface": target.surface, "heavy": true,
	}
	outcome["result"] = target.receive(hit)
	outcome["damage"] = hit["damage"] if outcome["result"] == &"hit" else 0.0
	Events.combat_outcome.emit(outcome)
