extends RefCounted
## Stand-ins for the parts that Places talks to, as docs/contracts.md describes them.


class FakeSave extends Node:
	var flags: RefCounted = load("res://save/world_flags.gd").new()


class FakeDialogue extends Node:
	var open: Array[StringName] = []
	var played: Array[StringName] = []
	var events: Node

	func active() -> bool:
		return not open.is_empty()

	func play(id: StringName) -> void:
		open.append(id)
		played.append(id)

	func close_all() -> void:
		while active():
			events.dialogue_finished.emit(open.pop_front())


## Moves on once per step, and remembers early fights and items, like the brief says.
class FakeQuests extends Node:
	var events: Node
	var save: Node
	var steps: Array[Dictionary] = []
	var index := 0
	var count := 0
	var early: Dictionary = {}
	var completed := false

	func setup(new_events: Node, new_save: Node) -> void:
		events = new_events
		save = new_save
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json"))
		for chapter: Dictionary in data.chapters:
			for step: Dictionary in chapter.steps:
				var known := step.duplicate()
				known.chapter = chapter.id
				known.last = step == chapter.steps[-1]
				steps.append(known)
		events.zone_entered.connect(func(id: StringName) -> void: _hear("reach", id))
		events.interacted.connect(func(id: StringName) -> void: _hear("interact", id))
		events.dialogue_finished.connect(func(id: StringName) -> void: _hear("talk", id))
		events.story_event.connect(func(id: StringName) -> void: _hear("event", id))
		events.encounter_cleared.connect(func(id: StringName) -> void: _hear("clear", id))
		events.item_collected.connect(func(id: StringName, _n: int) -> void: _hear("collect", id))

	func current() -> Dictionary:
		return {} if completed else steps[index]

	func begin() -> void:
		count = 0
		var step := current()
		events.quest_step_changed.emit(StringName(step.chapter), StringName(step.id), step.text)
		if step.start_dialogue != "":
			events.dialogue_requested.emit(StringName(step.start_dialogue))
		if step.type in ["clear", "collect"]:
			count = early.get(step.target, 0)
			if count >= step.count:
				_finish()

	func _hear(type: String, id: StringName) -> void:
		if completed:
			return
		var step := current()
		if step.type == type and step.target == String(id):
			count += 1
			if count >= step.count:
				_finish()
		elif type in ["clear", "collect"]:
			early[String(id)] = early.get(String(id), 0) + 1

	func _finish() -> void:
		var step := current()
		for flag: String in step.flags:
			save.flags.record(flag)
		if step.end_dialogue != "":
			events.dialogue_requested.emit(StringName(step.end_dialogue))
		if step.last:
			events.chapter_completed.emit(StringName(step.chapter))
		index += 1
		if index == steps.size():
			completed = true
			events.game_completed.emit()
		else:
			begin()

	func snapshot() -> Dictionary:
		return {"index": index, "count": count, "early": early.duplicate(), "completed": completed}

	func restore(value: Dictionary) -> void:
		index = value.index
		count = value.count
		early = value.early.duplicate()
		completed = value.completed


class FakePlayer extends CharacterBody3D:
	var control := true
	var yaw := 0.0

	func _init() -> void:
		add_to_group("player")

	func teleport(at: Vector3, new_yaw: float) -> void:
		position = at
		yaw = new_yaw

	func set_control(on: bool) -> void:
		control = on


class FlatTerrain extends Node3D:
	var info := {"places": {}}

	func height_at(_x: float, _z: float) -> float:
		return 10.0


class FlatWorld extends Node3D:
	var terrain := FlatTerrain.new()

	func _init() -> void:
		add_child(terrain)
