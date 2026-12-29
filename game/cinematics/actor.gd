extends Node3D
## One figure or prop of a cinematic. Its place depends only on the time, not on the frame rate.

const LOOK_SECONDS := 0.6

var model: CharacterModel
var spot := Vector3.ZERO

var _stage: Node3D
var _move := {}
var _turn := {"from": 0.0, "start": 0.0, "seconds": 0.0, "yaw": 0.0}
var _grow := {"from": 1.0, "to": 1.0, "start": 0.0, "seconds": 0.0}
var _held: StringName = &""
var _acted := false


func setup(stage: Node3D, entry: Dictionary) -> void:
	_stage = stage
	name = entry.id
	if entry.get("prop", false):
		_add_prop(entry.model)
	else:
		model = CharacterModel.new()
		add_child(model)
		model.setup(StringName(entry.model))
	spot = stage.spot(entry.at)
	_turn.yaw = stage.world_yaw(entry.get("yaw", 0.0))
	_turn.from = _turn.yaw
	pose(0.0)


func cue(cue_data: Dictionary) -> void:
	var time: float = cue_data.time
	pose(time)
	match cue_data.do:
		"act":
			if model:
				model.act(StringName(cue_data.anim), cue_data.get("seconds", 1.0), 0.2)
				_acted = true
		"hold":
			_held = StringName(cue_data.anim)
			if model:
				model.hold(_held)
		"release":
			if model:
				model.release(StringName(cue_data.anim))
			if _held == StringName(cue_data.anim):
				_held = &""
		"move":
			var to: Vector3 = _stage.spot(cue_data.to)
			_move = {"from": spot, "to": to, "start": time, "seconds": float(cue_data.get("seconds", 1.0))}
		"turn":
			_face(time, cue_data.get("seconds", LOOK_SECONDS), {"yaw": _stage.world_yaw(cue_data.yaw)})
		"look":
			_face(time, cue_data.get("seconds", LOOK_SECONDS), {"target": cue_data.target} if cue_data.has("target") else {"spot": _stage.spot(cue_data.at)})
		"grow":
			_grow = {"from": _part(_grow, time), "to": float(cue_data.to), "start": time, "seconds": float(cue_data.get("seconds", 0.0))}


func pose(time: float) -> void:
	var speed := 0.0
	var grounded := true
	if not _move.is_empty():
		if time >= _move.start + _move.seconds:
			spot = _move.to
			_move = {}
		else:
			var way: Vector3 = _move.to - _move.from
			spot = _move.from.lerp(_move.to, (time - _move.start) / _move.seconds)
			speed = _flat(way).length() / _move.seconds
			grounded = absf(way.y) <= _flat(way).length()
	var size := _part(_grow, time)
	visible = size > 0.01
	global_transform = Transform3D(Basis(Vector3.UP, _yaw_at(time)).scaled(Vector3.ONE * maxf(size, 0.01)), _stage.land(spot))
	if model:
		# The model forgets a held pose once an action has run over it.
		if _acted and not model.acting():
			_acted = false
			if _held != &"":
				model.release(_held)
				model.hold(_held)
		model.set_motion(speed / maxf(size, 0.01), grounded)


func _face(time: float, seconds: float, goal: Dictionary) -> void:
	var from := _yaw_at(time)
	_turn = goal
	_turn.merge({"from": from, "start": time, "seconds": seconds, "yaw": from})


func _yaw_at(time: float) -> float:
	var toward := Vector3.ZERO
	if _turn.has("target"):
		var other: Node3D = _stage.actor(_turn.target)
		if other:
			toward = other.spot - spot
	elif _turn.has("spot"):
		toward = _turn.spot - spot
	if _flat(toward).length() > 0.05:
		_turn.yaw = _yaw_of(toward)
	return lerp_angle(_turn.from, _turn.yaw, _eased(_turn, time))


func _part(change: Dictionary, time: float) -> float:
	return lerpf(change.from, change.to, _eased(change, time))


func _eased(change: Dictionary, time: float) -> float:
	return smoothstep(0.0, 1.0, (time - change.start) / change.seconds) if change.seconds > 0.0 else 1.0


func _yaw_of(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)


func _add_prop(id: String) -> void:
	var path := "res://models/props/%s.glb" % id
	if not ResourceLoader.exists(path):
		push_warning("Missing prop %s" % id)
		return
	var prop: Node3D = load(path).instantiate()
	add_child(prop)
	# The hidden player still stands somewhere here and must not be pushed.
	for body: CollisionObject3D in prop.find_children("*", "CollisionObject3D", true, false):
		body.collision_layer = 0
	for far: Node3D in prop.find_children("*_far", "MeshInstance3D", true, false):
		far.hide()
