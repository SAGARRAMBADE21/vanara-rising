class_name BodyLanguage
extends Node
## Makes a person take part in a conversation: turns to the one who speaks, nods, talks with the hands,
## and shows the mood of the line in the head and chest. Knows the dialogue only through the autoload `Dialogue`.
##
##     var language := BodyLanguage.new()
##     language.setup(&"rama", model)          # a pose the person keeps, like `sit`, comes third
##     model.add_child(language)

const EARSHOT := 15.0
const EYES := 1.7                 # height without a skeleton
const NECK := deg_to_rad(55.0)    # further than this the body has to turn
const NOD := deg_to_rad(5.0)
## For the speaker: how far the head bows in degrees (up is negative), and the pace of the gestures.
const MOODS := {
	"calm": [0.0, 1.0], "warm": [2.0, 1.0], "wonder": [-9.0, 0.9], "grave": [6.0, 0.85], "sad": [15.0, 0.7], "weary": [12.0, 0.7],
	"bitter": [8.0, 0.9], "stern": [-2.0, 0.95], "resolute": [-4.0, 1.1], "proud": [-7.0, 0.95], "angry": [1.0, 1.2],
	"afraid": [7.0, 1.2], "joyful": [-6.0, 1.15],
}

## Off for a body that a controller turns. It then reads `focus`.
var turns := true
## Off while the person walks or fights: only the head takes part.
var still := true
## Where this person looks, or Vector3.INF outside a conversation.
var focus := Vector3.INF

var _speaker := ""
var _model: CharacterModel
var _pose: StringName
var _home_yaw := 0.0
var _gaze := Gaze.new()
var _talking := false
var _bow := 0.0
var _pace := 1.0
var _since := 0.0
var _partner: Node3D
var _speaking_now := ""


## Turns head and chest after the animation, whatever the axes of the bones are.
class Gaze extends SkeletonModifier3D:
	var model: Node3D
	var yaw := 0.0
	var bow := 0.0

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		if not skeleton or absf(yaw) + absf(bow) < 0.001:
			return
		var turn := (skeleton.global_basis.orthonormalized().inverse() * model.global_basis.orthonormalized()).orthonormalized()
		for part: Array in [["chest", 0.3], ["head", 0.7]]:
			var bone := skeleton.find_bone(part[0])
			if bone < 0:
				continue
			var way := Basis(Vector3.UP, yaw * part[1]) * Basis(Vector3.RIGHT, -bow * part[1])
			var pose := skeleton.get_bone_global_pose(bone)
			pose.basis = turn * way * turn.inverse() * pose.basis
			skeleton.set_bone_global_pose(bone, pose)


func setup(speaker: StringName, model: CharacterModel, pose: StringName = &"") -> void:
	_speaker = speaker
	_model = model
	_pose = pose
	_home_yaw = model.rotation.y
	_gaze.model = model


func _ready() -> void:
	add_to_group(&"speakers")
	if _model.skeleton:
		_model.skeleton.add_child(_gaze)
	Dialogue.line_shown.connect(_on_line)
	Dialogue.closed.connect(_on_closed)


func _exit_tree() -> void:
	if not _gaze.is_inside_tree():
		_gaze.free()


func eyes() -> Vector3:
	return _model.bone_position(&"head") if _model.skeleton else _model.global_position + Vector3.UP * EYES


func talking() -> bool:
	return _talking


func _on_line(speaker: String, _text: String, mood: String) -> void:
	_since = 0.0
	var before := _speaking_now
	_speaking_now = speaker
	_bow = 0.0
	if speaker == _speaker:
		var manner: Array = MOODS.get(mood, MOODS.calm)
		_bow = deg_to_rad(manner[0])
		_pace = manner[1]
		# To the one who spoke before, or to Hanuman.
		if not is_instance_valid(_partner) or before != "" and before != _speaker:
			_partner = _find(before)
		if not _partner:
			_partner = _find("hanuman")
		if mood == "joyful" and still and _pose == &"":
			_model.act(&"cheer", 1.6)
	else:
		_partner = _find(speaker)


func _on_closed(_id: StringName) -> void:
	_speaking_now = ""
	_partner = null
	_bow = 0.0


## The nearest one of that name who can be heard.
func _find(speaker: String) -> Node3D:
	var found: Node3D
	var best := EARSHOT
	for other in get_tree().get_nodes_in_group(&"speakers"):
		var far: float = other._model.global_position.distance_to(_model.global_position)
		if other != self and other._speaker == speaker and far < best:
			best = far
			found = other._model
	if not found and speaker == "hanuman":
		var player := get_tree().get_first_node_in_group(&"player") as Node3D
		if player and not player.is_ancestor_of(_model) and player.global_position.distance_to(_model.global_position) < EARSHOT:
			found = player
	return found


func _process(delta: float) -> void:
	_since += delta
	_gesture(_speaking_now == _speaker and _speaking_now != "" and still and _pose == &"")
	var yaw := 0.0
	var bow := _bow
	focus = Vector3.INF
	if is_instance_valid(_partner) and _partner.is_inside_tree():
		focus = _eyes_of(_partner)
		var way := (_model.global_basis.orthonormalized().inverse() * (focus - eyes()))
		yaw = atan2(-way.x, -way.z)
		if turns and still and _pose == &"" and absf(yaw) > NECK * 0.5:
			_model.rotation.y = lerp_angle(_model.rotation.y, _model.rotation.y + yaw, 1.0 - exp(-3.0 * delta))
		yaw = clampf(yaw, -NECK, NECK)
		bow += clampf(-atan2(way.y, Vector2(way.x, way.z).length()), -0.35, 0.35)
		bow += _nod()
	elif turns and _speaking_now == "" and _pose == &"":
		_model.rotation.y = lerp_angle(_model.rotation.y, _home_yaw, 1.0 - exp(-1.5 * delta))
	var ease := 1.0 - exp(-6.0 * delta)
	_gaze.yaw = lerpf(_gaze.yaw, yaw, ease)
	_gaze.bow = lerpf(_gaze.bow, bow, ease)


## A speaker stresses the words a little. A listener nods once, a moment after the other has begun.
func _nod() -> float:
	if _speaking_now == _speaker:
		return sin(_since * 2.3 * _pace) * sin(_since * 0.9) * NOD * 0.5
	if _since > 1.4 and _since < 2.2:
		return sin((_since - 1.4) / 0.8 * PI) * NOD * 1.6
	return 0.0


func _gesture(wanted: bool) -> void:
	if wanted != _talking:
		_talking = wanted
		if wanted:
			_model.hold(&"talk")
		else:
			_model.release(&"talk")
	if _talking and _model.player and not _model.acting():
		_model.player.speed_scale = _pace


func _eyes_of(someone: Node3D) -> Vector3:
	if someone is CharacterModel and someone.skeleton:
		return someone.bone_position(&"head")
	return someone.global_position + Vector3.UP * EYES
