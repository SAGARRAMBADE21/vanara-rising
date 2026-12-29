extends SceneTree
## Wrong behaviour found where the saves meet the real Quests and Dialogue. Each case stands alone.


var checks := 0
var failures := 0
var save: Node
var quests: Node
var dialogue: Node
var events: Node
var steps: Array[String] = []
var asked: Array[String] = []


func _check(ok: bool, label: String, seen: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, "  seen: ", seen)


func _path(slot := 0) -> String:
	return save.folder.path_join("slot_%d.json" % slot)


func _file(slot := 0) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_path(slot)))


func _hear_all() -> void:
	while dialogue.active():
		dialogue.advance()


func _enter(chapter: String, step: String) -> void:
	save.new_game()
	quests.jump_to(chapter, step)
	_hear_all()
	steps.clear()
	asked.clear()


func _settle() -> void:
	await process_frame
	await process_frame


func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	quests = root.get_node("Quests")
	dialogue = root.get_node("Dialogue")
	events = root.get_node("Events")
	save.folder = "user://test_save_quest_faults_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	events.quest_step_changed.connect(func(_c: StringName, s: StringName, _t: String) -> void: steps.append(String(s)))
	events.dialogue_requested.connect(func(id: StringName) -> void: asked.append(String(id)))
	var only := OS.get_cmdline_user_args()
	for case: String in ["end_dialogue", "new_world", "reward_at_chapter_end"]:
		if only.is_empty() or case in only:
			await call("_" + case)
			_hear_all()
			for slot in 3:
				save.delete_slot(slot)
	DirAccess.remove_absolute(save.folder)
	if not failures:
		print("OK save_quest_faults ", checks)
	quit(1 if failures else 0)


# The chapter-end autosave is written while the chapter's last dialogue is on its first line.
func _end_dialogue() -> void:
	for at: Array in [["ch1_river", "vow", "interacted", "vow_fire", "ch1_vow"],
			["ch7_leap", "flight", "story_event", "flight_done", "ch7_end"]]:
		_enter(at[0], at[1])
		events.emit_signal(at[2], StringName(at[3]))
		_check(dialogue.active(), "end_dialogue: %s is open" % at[4])
		asked.clear()
		_check(save.load_slot(), "end_dialogue: load")
		await _settle()
		_check(at[4] in asked, "end_dialogue: %s was not heard, so it comes back" % at[4], asked)


# Load or start anew first, then change the scene, as the contract asks.
func _new_world() -> void:
	save.new_game()
	save.save_now()
	_check(save.load_slot(), "new_world: load")
	await _check_new_scene("load")
	save.new_game()
	await _check_new_scene("new game")


func _check_new_scene(after: String) -> void:
	var script := GDScript.new()
	script.source_code = """extends Node
var heard := []
func _ready() -> void:
	get_node("/root/Events").quest_step_changed.connect(func(_c, s, _t): heard.append("step " + s))
	get_node("/root/Events").mood_requested.connect(func(m, _s): heard.append("mood " + m))
	get_node("/root/Dialogue").line_shown.connect(func(_s, _t, _m): heard.append("line"))
	get_node("/root/Quests").announce()
"""
	script.reload()
	var scene := PackedScene.new()
	var node := Node.new()
	node.set_script(script)
	scene.pack(node)
	node.free()
	change_scene_to_packed(scene)
	for i in 5:
		await process_frame
	_check(current_scene != null and current_scene.heard == ["mood dawn", "step pray", "line"],
		"new_world: after a %s the new scene hears the step, the mood and the first line" % after,
		[current_scene.heard, "dialogue open: %s" % dialogue.active()])
	current_scene.free()


# The world answers a chapter's last flag with an item, by the pickup rule: flag first, then the item.
func _reward_at_chapter_end() -> void:
	_enter("ch1_river", "vow")
	var reward := func(key: String) -> void:
		if key == "ch1/vow":
			save.flags.record("pickup/vow_mango")
			events.item_collected.emit(&"mango", 1)
	events.flag_recorded.connect(reward)
	events.interacted.emit(&"vow_fire")
	events.flag_recorded.disconnect(reward)
	_check(quests.snapshot().items.get("mango", 0) == 1, "reward: collected in the live game")
	var file := _file()
	_check("pickup/vow_mango" not in file.flags.facts or file.progress.quests.items.get("mango", 0) == 1,
		"reward: the save does not hold the flag without the item", [file.flags.facts, file.progress.quests.items])
