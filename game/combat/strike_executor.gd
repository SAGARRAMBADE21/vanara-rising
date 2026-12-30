class_name StrikeExecutor
extends Node
## Runs one strike at a time for a player or an enemy. The controller calls tick() once each physics tick,
## after it has moved the body. The physics space shows the others where they stood at the end of the last tick.

signal phase_changed(phase: StringName)
signal landed(outcome: Dictionary)

## Player, enemy and ally layers. Bodies and hurtbox areas on them can be struck.
const TARGET_LAYERS := 0b1110
const COVER := 1 | 64  # World and climbable faces.
const ARC := deg_to_rad(70.0)
const ARC_HEIGHT := 1.2
const ARC_SHOULDER := 0.4
const MARGIN := 0.02
const MOST_SHAPES := 256

## Multiplies the damage of every strike: a stronger gada, a charged blow.
var power := 1.0

var _body: CharacterBody3D
var _combatant: Combatant
var _model: CharacterModel
var _window := StrikeWindow.new()
var _ball := SphereShape3D.new()
var _def: AttackDef
var _tick := 0
var _phase: StringName = &"idle"
var _clip := ""
var _from := Vector3.ZERO
# Changes whenever a strike starts or ends, so that tick() notices when a listener did either.
var _serial := 0


func setup(body: CharacterBody3D, combatant: Combatant, model: CharacterModel) -> void:
	_body = body
	_combatant = combatant
	_model = model
	# The controller shows the stagger or the fall, so the model is left alone here.
	combatant.staggered.connect(func(_seconds: float) -> void: _end())
	combatant.defeated.connect(_end)


func start(def: AttackDef) -> bool:
	if busy() or not _combatant.can_act() or _combatant.stamina < def.stamina:
		return false
	if not _window.begin(def.windup, def.active, def.recovery):
		return false
	_serial += 1
	_def = def
	_ball.radius = def.radius
	_model.act(def.anim, float(_length()) / Engine.physics_ticks_per_second)
	_clip = _model.player.current_animation if _model.player else ""
	_tick = -1
	_from = _weapon_position()
	_tick = 0
	_combatant.spend_stamina(def.stamina)
	_show_phase()
	return true


func cancel() -> void:
	if busy():
		_model.stop_act()
		_end()


func busy() -> bool:
	return _window.running()


func phase() -> StringName:
	return _phase


func tick() -> void:
	if not busy():
		return
	var serial := _serial
	_pose()
	var to := _weapon_position()
	if _phase == &"active":
		var touched := _sweep(_from, to)
		for target: Node3D in touched:
			if is_instance_valid(target):
				_contact(target, touched[target])
			if serial != _serial:
				return
	_from = to
	_window.advance()
	_tick += 1
	_show_phase()


func _contact(target: Node3D, point: Vector3) -> void:
	if _body.is_queued_for_deletion() or target.is_queued_for_deletion():
		return
	var other: Combatant = target.call(&"get_combatant")
	if other == _combatant or other.team == _combatant.team:
		return
	# Test cover before claiming. A fighter may come out during the same active window.
	var from := _body.global_position + Vector3.UP * ARC_HEIGHT
	var to := target.global_position + Vector3.UP * ARC_HEIGHT
	var ray := PhysicsRayQueryParameters3D.create(from, to, COVER)
	if not _body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return
	if not _window.claim(target.get_instance_id()):
		return
	var hit := {"attacker": _combatant, "strike": _def, "damage": _def.damage * power, "position": point}
	var outcome := {
		"attacker_id": _body.get_instance_id(), "target_id": target.get_instance_id(), "strike": _def.id, "tick": _tick,
		"position": point, "surface": other.surface, "heavy": _def.heavy,
	}
	outcome["result"] = other.receive(hit)
	outcome["damage"] = hit["damage"] if outcome["result"] == &"hit" else 0.0
	landed.emit(outcome)
	Events.combat_outcome.emit(outcome)


## Every fighter the ball touches on its way, in order, with the point of contact on the shape that was struck.
func _sweep(from: Vector3, to: Vector3) -> Dictionary[Node3D, Vector3]:
	var space := _body.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = TARGET_LAYERS
	query.collide_with_areas = true
	query.exclude = [_body.get_rid()]
	# A ball on a straight way fills a capsule. That says who is touched, the cast then says when and where.
	query.shape = _ball
	query.transform.origin = from
	var way := to - from
	if way.length() > 0.001:
		var capsule := CapsuleShape3D.new()
		capsule.radius = _ball.radius
		capsule.height = way.length() + _ball.radius * 2.0
		query.shape = capsule
		query.transform = Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())), from + way * 0.5)
	var struck: Dictionary[RID, Node3D] = {}  # null for things that are no fighter
	for row in space.intersect_shape(query, MOST_SHAPES):
		struck[row["rid"]] = _fighter(row["collider"])
	query.shape = _ball
	query.transform = Transform3D(Basis.IDENTITY, from)
	# The cast passes over what the ball already touches where it starts.
	var at_start: Dictionary[RID, bool] = {}
	for row in space.intersect_shape(query, MOST_SHAPES):
		at_start[row["rid"]] = true
	var contacts: Array[Dictionary] = []
	for rid in struck:
		if struck[rid] == null:
			continue
		var others: Array[RID] = struck.keys()
		others.erase(rid)
		others.append(_body.get_rid())
		query.exclude = others
		query.transform.origin = from
		query.motion = way
		query.margin = 0.0
		var share := 0.0 if at_start.has(rid) else space.cast_motion(query)[1]
		query.transform.origin = from + way * share
		query.motion = Vector3.ZERO
		query.margin = MARGIN  # only to read the point: that this one is touched is already known
		var rest := space.get_rest_info(query)
		var point: Vector3 = rest["point"] if rest.get("rid") == rid else query.transform.origin
		contacts.append({"target": struck[rid], "share": share, "point": point})
	contacts.sort_custom(func(one: Dictionary, two: Dictionary) -> bool: return one["share"] < two["share"])
	var touched: Dictionary[Node3D, Vector3] = {}
	for contact in contacts:
		if not touched.has(contact["target"]):
			touched[contact["target"]] = contact["point"]
	return touched


func _fighter(node: Node) -> Node3D:
	while node and not node.is_in_group(&"combatant"):
		node = node.get_parent()
	return node as Node3D


func _weapon_position() -> Vector3:
	var forward := -_body.global_basis.z.normalized()
	if _def.from_body:
		return _body.global_position + Vector3.UP * ARC_HEIGHT + forward * _def.reach
	if _model.skeleton:
		return _model.bone_position(&"hand_r") + forward * _def.reach
	var share := clampf(float(_tick - _def.windup + 1) / _def.active, 0.0, 1.0)
	var side := forward.rotated(Vector3.UP, lerpf(-ARC, ARC, share))
	return _body.global_position + Vector3.UP * ARC_HEIGHT + side * (ARC_SHOULDER + _def.reach)


## The animation runs on drawn frames. Put it where this tick needs it, or the reach would depend on the frame rate.
func _pose() -> void:
	var player := _model.player
	if player and _clip != "" and player.current_animation == _clip:
		player.seek(player.current_animation_length * _tick / _length(), true)


func _length() -> int:
	return _def.windup + _def.active + _def.recovery


func _show_phase() -> void:
	var now: StringName = &"idle"
	if busy():
		now = &"windup" if _tick < _def.windup else &"active" if _tick < _def.windup + _def.active else &"recovery"
	if now != _phase:
		_phase = now
		phase_changed.emit(now)


func _end() -> void:
	if busy():
		_serial += 1
		_window.cancel()
		_show_phase()
