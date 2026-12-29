class_name AllySquad
extends Node3D
## Brings the vanaras who fight beside the player in a step of the story, and takes them away when it is over.
## The groups are under `squads` in data/allies.json. Belongs beside the world, at the origin.

const ALLY := preload("res://actors/allies/ally.tscn")
const DATA := "res://data/allies.json"
const WORLD := 1
## They come leaping from this far behind the player.
const FROM := 30.0

var _squads: Dictionary = {}
var _present: StringName = &""
var _wanted: StringName = &""


func _ready() -> void:
	_squads = JSON.parse_string(FileAccess.get_file_as_string(DATA)).squads
	Events.quest_step_changed.connect(_on_step)
	Events.game_completed.connect(dismiss)
	var now: Dictionary = Quests.current()
	if not now.is_empty():
		_on_step.call_deferred(StringName(now.chapter_id), StringName(now.id), "")


func _on_step(chapter: StringName, step: StringName, _text: String) -> void:
	for id: String in _squads:
		if _squads[id].chapter == String(chapter) and String(step) in _squads[id].steps:
			summon(StringName(id))
			return
	dismiss()


## Those who are here, without the ones who are leaving.
func members() -> Array[Ally]:
	var here: Array[Ally] = []
	for child in get_children():
		if child is Ally and not child.is_queued_for_deletion() and child.state != Ally.State.LEAVE:
			here.append(child)
	return here


func summon(id: StringName) -> void:
	_wanted = id


## Waits for the player, who may enter the tree after the squad.
func _physics_process(_delta: float) -> void:
	if _wanted == _present or _wanted == &"":
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if not player:
		return
	var id := _wanted
	clear()
	_wanted = id
	_present = id
	var kinds: Array = _squads[String(id)].kinds
	for i in kinds.size():
		var ally: Ally = ALLY.instantiate()
		ally.kind = StringName(kinds[i])
		ally.position = _arrival(player, i)
		add_child(ally)


## They cheer, leap away and are gone.
func dismiss() -> void:
	_present = &""
	_wanted = &""
	for ally in members():
		ally.leave()


## Everyone is gone at once.
func clear() -> void:
	_present = &""
	_wanted = &""
	for child in get_children():
		child.queue_free()


## A place on the ground behind the player, out of sight of the camera, else close by.
func _arrival(player: Node3D, index: int) -> Vector3:
	var back := player.global_basis.z
	back.y = 0.0
	back = back.normalized()
	var spread := (index - 2.5) * 0.16
	for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
		for far: float in [FROM, 12.0]:
			var ground := _ground(player.global_position + back.rotated(Vector3.UP, turn + spread) * (far + index % 2 * 2.0))
			if ground != Vector3.INF:
				return ground
	return player.global_position + back.rotated(Vector3.UP, spread * 2.0) * 3.0


func _ground(at: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	for above: float in [2.0, 12.0]:
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * above, at + Vector3.DOWN * 12.0, WORLD)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and hit.normal.y > 0.7:
			return hit.position
	return Vector3.INF
