extends SceneTree
## Shared by the quest and dialogue tests: the fixture data, a log of what was announced, and the checks.

const QUESTS := "res://tests/fixtures/quests.json"
const DIALOGUE := "res://tests/fixtures/dialogue"

var events: Node
var save: Node
var quests: Node
var dialogue: Node
var heard: Array[String] = []
var checks := 0
var faults := 0


func set_up() -> void:
	await process_frame
	events = root.get_node("Events")
	save = root.get_node("Save")
	quests = root.get_node("Quests")
	dialogue = root.get_node("Dialogue")
	if save.get("flags") == null:
		save.set_script(load("res://tests/fixtures/save_stub.gd"))
		save.flags.events = events
	# Saves of its own accord at the end of a chapter, never in the player's folder.
	if "folder" in save:
		save.folder = "user://test_quests_%d" % OS.get_process_id()
	same(quests.load_data(QUESTS), true, "the fixture loads")
	same(dialogue.load_folder(DIALOGUE), true, "the dialogue fixture loads")
	events.quest_step_changed.connect(func(c: StringName, s: StringName, _t: String) -> void: heard.append("step %s/%s" % [c, s]))
	events.chapter_started.connect(func(c: StringName, _t: String) -> void: heard.append("start %s" % c))
	events.chapter_completed.connect(func(c: StringName) -> void: heard.append("end %s" % c))
	events.game_completed.connect(func() -> void: heard.append("game completed"))
	events.flag_recorded.connect(func(key: String) -> void: heard.append("flag %s" % key))
	events.mood_requested.connect(func(mood: StringName, _s: float) -> void: heard.append("mood %s" % mood))
	events.dialogue_requested.connect(func(id: StringName) -> void: heard.append("ask %s" % id))
	events.dialogue_finished.connect(func(id: StringName) -> void: heard.append("finished %s" % id))
	dialogue.closed.connect(func(id: StringName) -> void: heard.append("closed %s" % id))


func same(got: Variant, wanted: Variant, what: String) -> void:
	checks += 1
	if typeof(got) != typeof(wanted) or got != wanted:
		faults += 1
		print("FAIL %s: got %s, wanted %s" % [what, got, wanted])


## The part of the log since the last call.
func news() -> Array[String]:
	var list := heard.duplicate()
	heard.clear()
	return list


func at() -> String:
	var step: Dictionary = quests.current()
	return "" if step.is_empty() else "%s/%s" % [step["chapter_id"], step["id"]]


func forget() -> void:
	save.flags.restore({"version": 1, "facts": []})


## Listens to every open and waiting dialogue to the end.
func listen() -> void:
	while dialogue.active():
		dialogue.advance()


## What the world, the fights and the interface would emit for a step.
func send(type: String, target: String) -> void:
	match type:
		"reach": events.zone_entered.emit(StringName(target))
		"interact": events.interacted.emit(StringName(target))
		"collect": events.item_collected.emit(StringName(target), 1)
		"clear": events.encounter_cleared.emit(StringName(target))
		"event": events.story_event.emit(StringName(target))
		"talk":
			events.dialogue_requested.emit(StringName(target))
			listen()


func through_json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


func finish(title: String) -> void:
	if "folder" in save:
		var folder: String = save.folder
		if folder.begins_with("user://test_quests_") and DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file))
			DirAccess.remove_absolute(folder)
	if faults == 0:
		print("OK %s %d" % [title, checks])
	quit(1 if faults > 0 else 0)
