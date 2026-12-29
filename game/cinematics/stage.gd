extends Node3D
## The set of one cinematic: where things are, who stands there and what the camera sees at any time.

const Actor := preload("res://cinematics/actor.gd")
const FOV := 50.0
const CAMERA_CLEARANCE := 0.25

var camera := Camera3D.new()
var length := 0.0

var _terrain: Object
var _origin := Vector3.ZERO
var _yaw := 0.0
var _on_ground := true
var _actors: Dictionary[String, Actor] = {}
var _cues: Array = []
var _next_cue := 0
var _shots: Array[Dictionary] = []
var _shake := 0.0
var _last_time := 0.0


## By time, and in the order of the file where the times are equal.
static func in_order(list: Array) -> Array:
	var order := range(list.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return list[a].time < list[b].time or (list[a].time == list[b].time and a < b))
	return order.map(func(i: int) -> Dictionary: return list[i])


## Answers what is wrong, or nothing.
func build(data: Dictionary, world: Node) -> String:
	# Everything here moves once a frame, not once a physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	_terrain = world.terrain if world else null
	_yaw = deg_to_rad(data.get("yaw", 0.0))
	_on_ground = data.get("ground", true)
	if data.get("shots", []).is_empty():
		return "no file or no shots"
	if _on_ground and not _terrain:
		return "no world to stand on"
	if data.has("place"):
		if not _terrain or not _terrain.info.places.has(data.place):
			return "unknown place %s" % data.place
		_origin = _terrain.place(data.place)
	else:
		_origin = _vector(data.get("origin", [0, 0, 0]))
	for shot: Dictionary in data.shots:
		var from: Dictionary = shot.from
		var to: Dictionary = shot.get("to", from)
		_shots.append({
			"start": length, "seconds": float(shot.seconds), "ease": shot.get("ease", "linear"), "sway": float(shot.get("sway", 0.0)),
			"at": world_point(from.at), "to_at": world_point(to.at),
			"look": world_point(from.look), "to_look": world_point(to.look),
			"fov": float(from.get("fov", FOV)), "to_fov": float(to.get("fov", from.get("fov", FOV))),
		})
		length += float(shot.seconds)
	for entry: Dictionary in data.get("actors", []):
		var actor := Actor.new()
		add_child(actor)
		actor.setup(self, entry)
		_actors[entry.id] = actor
	_cues = in_order(data.get("cues", []))
	return ""


func pose(time: float) -> void:
	while _next_cue < _cues.size() and _cues[_next_cue].time <= time:
		var cue: Dictionary = _cues[_next_cue]
		_next_cue += 1
		if _actors.has(cue.actor):
			_actors[cue.actor].cue(cue)
		else:
			push_warning("Cinematic cue for unknown actor %s" % cue.actor)
	for id in _actors:
		_actors[id].pose(time)
	_frame(time)
	_last_time = time


func actor(id: String) -> Actor:
	return _actors.get(id)


func effect(event: Dictionary, seconds: float) -> void:
	var path := "res://cinematics/effects/%s.gd" % event.effect
	if not ResourceLoader.exists(path):
		push_warning("Missing cinematic effect %s" % event.effect)
		return
	var node: Node3D = load(path).new()
	add_child(node)
	var from := world_point(event.at)
	node.play(from, world_point(event.to) if event.has("to") else from, seconds)


func shake(strength: float) -> void:
	if Settings.get_value("camera_shake") and not Settings.get_value("reduced_motion"):
		_shake = clampf(_shake + strength, 0.0, 1.0)


## A place of the file as x and z in the world, with y still as the file means it.
func spot(value: Array) -> Vector3:
	var at := _vector(value).rotated(Vector3.UP, _yaw) + _origin
	if _on_ground:
		at.y = value[1]
	return at


func land(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y + _terrain.height_at(at.x, at.z), at.z) if _on_ground else at


func world_point(value: Array) -> Vector3:
	return land(spot(value))


func world_yaw(degrees: float) -> float:
	return deg_to_rad(degrees) + _yaw


func _vector(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])


func _frame(time: float) -> void:
	var shot := _shots[0]
	for candidate in _shots:
		if candidate.start <= time:
			shot = candidate
	var t := clampf((time - shot.start) / shot.seconds, 0.0, 1.0)
	match shot.ease:
		"in": t = t * t
		"out": t = 1.0 - (1.0 - t) * (1.0 - t)
		"in_out": t = smoothstep(0.0, 1.0, t)
	var at: Vector3 = shot.at.lerp(shot.to_at, t)
	if _on_ground:
		at.y = maxf(at.y, _terrain.height_at(at.x, at.z) + CAMERA_CLEARANCE)
	var look: Vector3 = shot.look.lerp(shot.to_look, t) - at
	var view := Basis.IDENTITY
	if look.length() > 0.001:
		view = Basis.looking_at(look, Vector3.FORWARD if absf(look.normalized().y) > 0.999 else Vector3.UP)
	camera.fov = lerpf(shot.fov, shot.to_fov, t)
	camera.global_transform = Transform3D(view * _hand(time, shot.sway), at)


## The small unrest of a camera held by hand, and the shake of a blow.
func _hand(time: float, sway: float) -> Basis:
	if Settings.get_value("reduced_motion"):
		return Basis.IDENTITY
	var turn := Vector3(sin(time * 1.1) + 0.5 * sin(time * 2.7 + 1.3), sin(time * 0.8 + 2.0) + 0.5 * sin(time * 2.1), 0.4 * sin(time * 0.7)) * sway * 0.006
	if _shake > 0.0:
		turn += Vector3(sin(time * 83.0), cos(time * 66.0), 0.0) * _shake * 0.02
		_shake = move_toward(_shake, 0.0, (time - _last_time) * 3.0)
	return Basis.from_euler(turn)
