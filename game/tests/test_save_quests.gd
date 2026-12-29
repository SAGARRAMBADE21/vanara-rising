extends SceneTree
## The saves together with the real Quests, Dialogue and story data.


class Zone extends Node:
	var key: String
	var state: Variant
	var seen: Array
	var refuse := false

	func _init(id: String, value: Variant, log: Array = []) -> void:
		key = id
		state = value
		seen = log
		add_to_group("saved")
		if id == "player":
			add_to_group("player")

	func save_key() -> String:
		return key

	func snapshot() -> Variant:
		return state

	func restore(value: Variant) -> bool:
		var step: Dictionary = get_node("/root/Quests").current()
		seen.append([key, step.get("id", ""), get_node("/root/Save").flags.contains("ch1/prayed")])
		if refuse:
			return false
		state = value
		return true


var checks := 0
var failures := 0
var save: Node
var quests: Node
var dialogue: Node
var events: Node
var steps: Array[String] = []
var asked: Array[String] = []
var finished: Array[String] = []


func _check(ok: bool, label: String, seen: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, "  seen: ", seen)


func _path(slot := 0) -> String:
	return save.folder.path_join("slot_%d.json" % slot)


func _file(slot := 0) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_path(slot)))


func _write(file_path: String, data: Dictionary) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _at() -> String:
	return quests.current().get("id", "")


func _add(zone: Zone) -> Zone:
	root.add_child(zone)
	return zone


func _hear_all() -> void:
	while dialogue.active():
		dialogue.advance()


func _news() -> void:
	steps.clear()
	asked.clear()
	finished.clear()


# A restored step is announced at the end of the frame.
func _settle() -> void:
	await process_frame
	await process_frame


func _enter(chapter: String, step: String) -> void:
	save.new_game()
	quests.jump_to(chapter, step)
	_hear_all()
	_news()


func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	quests = root.get_node("Quests")
	dialogue = root.get_node("Dialogue")
	events = root.get_node("Events")
	save.folder = "user://test_save_quests_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	events.quest_step_changed.connect(func(_c: StringName, s: StringName, _t: String) -> void: steps.append(String(s)))
	events.dialogue_requested.connect(func(id: StringName) -> void: asked.append(String(id)))
	events.dialogue_finished.connect(func(id: StringName) -> void: finished.append(String(id)))
	_check(not quests.chapters().is_empty(), "the real quests are loaded")
	var only := OS.get_cmdline_user_args()
	for case: String in ["checkpoint", "chapter_ends", "order", "arrival_order", "open_dialogue", "queued_dialogue",
			"heard_dialogue", "talk_step", "partial_counts", "early_events", "refused_falls_back", "refused_twice",
			"slots", "new_game", "after_the_end"]:
		if only.is_empty() or case in only:
			save.new_game()
			_hear_all()
			_news()
			await call("_" + case)
			for node in get_nodes_in_group("saved"):
				node.free()
			for slot in 3:
				save.delete_slot(slot)
	DirAccess.remove_absolute(save.folder)
	if not failures:
		print("OK save_quests ", checks)
	quit(1 if failures else 0)


func _checkpoint() -> void:
	events.interacted.emit(&"sun_offering")
	events.checkpoint_reached.emit(&"great_branch", Vector3(1, 2, 3))
	var file := _file()
	_check(file.progress.quests.step == "branch" and file.checkpoint.id == "great_branch", "the running step", file)
	_check(file.flags.facts == ["ch1/prayed"], "the flag of the step before", file.flags.facts)
	events.zone_entered.emit(&"great_branch")
	_check(_file().progress.quests.step == "branch", "a step alone does not save")
	_check(save.load_slot() and _at() == "branch", "back to the checkpoint", _at())
	_check(not save.flags.contains("ch1/branch"), "without the later flag")
	await _settle()
	_check(steps == ["branch", "courtyard", "branch"], "the step is announced once", steps)
	events.zone_entered.emit(&"great_branch")
	_check(_at() == "courtyard" and save.flags.contains("ch1/branch"), "and can be done again", _at())


# The last step of every chapter, with its real target.
func _chapter_ends() -> void:
	var list: Array = quests.chapters()
	var signals := {"reach": "zone_entered", "interact": "interacted", "talk": "dialogue_finished", "event": "story_event"}
	for i in list.size():
		var last: String = list[i].steps[-1].id
		_enter(list[i].id, last)
		var step: Dictionary = quests.current()
		events.emit_signal(signals[step.type], StringName(step.target))
		var stored: Dictionary = _file().progress.quests
		var next: String = list[i + 1].steps[0].id if i + 1 < list.size() else ""
		_check(stored.step == next and stored.finished == (next == ""), list[i].id + ": the save holds the next chapter", stored)
		_check(step.flags.all(func(f: String) -> bool: return f in _file().flags.facts), list[i].id + ": and the last flags")
		_check(save.load_slot() and _at() == next, list[i].id + ": loads there", _at())
		_hear_all()


func _order() -> void:
	events.interacted.emit(&"sun_offering")
	var seen: Array = []
	for id: String in ["gate", "player", "lamp"]:
		_add(Zone.new(id, 1, seen))
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	save.new_game()
	_check(save.load_slot(), "order: load")
	_check(seen == [["player", "branch", true], ["gate", "branch", true], ["lamp", "branch", true]],
		"facts and quests, then the player, then the triggers", seen)


# As the contract asks: load first, then build the new world.
func _arrival_order() -> void:
	events.interacted.emit(&"sun_offering")
	for id: String in ["gate", "player"]:
		_add(Zone.new(id, 1))
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	save.new_game()
	_check(save.load_slot(), "arrival_order: load")
	for node in get_nodes_in_group("saved"):
		node.free()
	var seen: Array = []
	var world := Node.new()
	world.add_child(Zone.new("gate", 0, seen))
	world.add_child(Zone.new("player", 0, seen))
	root.add_child(world)
	_check(seen == [["player", "branch", true], ["gate", "branch", true]], "the same order in a new world", seen)
	world.free()


func _open_dialogue() -> void:
	save.new_game()
	_check(dialogue.active(), "the first step opens with a dialogue")
	dialogue.advance()
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	_check(dialogue.active(), "saving leaves the dialogue open")
	_hear_all()
	_news()
	_check(save.load_slot() and not dialogue.active(), "loading closes nothing half heard into the new state")
	await _settle()
	_check(asked == ["ch1_wake"] and dialogue.active(), "the start dialogue is asked for again", asked)
	_check(finished.is_empty() and _at() == "pray", "nothing counts as heard", finished)


# The end dialogue of one chapter is open and the start dialogue of the next one waits.
func _queued_dialogue() -> void:
	_enter("ch1_river", "vow")
	events.interacted.emit(&"vow_fire")
	_check(_file().progress.quests.step == "enter" and dialogue.active(), "saved with a dialogue open and one waiting")
	_check(save.load_slot(), "queued_dialogue: load")
	_news()
	await _settle()
	_check(asked.has("ch2_after_first_duel") and dialogue.active(), "the waiting start dialogue comes back", asked)
	_hear_all()
	events.zone_entered.emit(&"matanga_forest")
	_check(_at() == "tiger", "and the story goes on", _at())


func _heard_dialogue() -> void:
	save.new_game()
	_hear_all()
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	_news()
	_check(save.load_slot(), "heard_dialogue: load")
	await _settle()
	_check(steps == ["pray"] and asked.is_empty(), "a start dialogue heard to the end is not played again", asked)


func _talk_step() -> void:
	_enter("ch1_river", "strangers")
	events.dialogue_requested.emit(&"ch1_strangers")
	dialogue.advance()
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	_hear_all()
	_check(_at() == "proof", "the talk completes the step")
	_check(save.load_slot() and _at() == "strangers", "a talk half heard in the save is not done", _at())
	await _settle()
	_check(not dialogue.active() and not save.flags.contains("ch1/strangers"), "no credit after the load")
	events.dialogue_requested.emit(&"ch1_strangers")
	_hear_all()
	_check(_at() == "proof", "and it can be held again", _at())


func _partial_counts() -> void:
	_enter("ch2_forest", "flowers")
	for i in 3:
		save.flags.record("flower/%d" % i)
		events.item_collected.emit(&"gajapushpi", 1)
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	events.item_collected.emit(&"gajapushpi", 1)
	_check(save.load_slot() and quests.current().done == 3, "three of five flowers", quests.current())
	for i in 2:
		_check(_at() == "flowers", "not done early")
		events.item_collected.emit(&"gajapushpi", 1)
	_check(_at() == "raiders", "done at five", _at())
	_enter("ch5_cave", "lamps")
	events.interacted.emit(&"cave_lamp")
	events.interacted.emit(&"cave_lamp")
	save.checkpoint(&"b", Vector3.ZERO, 0.0)
	events.interacted.emit(&"cave_lamp")
	_check(save.load_slot() and quests.current().done == 2, "two of three lamps", quests.current())
	events.interacted.emit(&"cave_lamp")
	_check(_at() == "watcher", "done at three", _at())


# Flowers and a fight finished before their steps, saved in between.
func _early_events() -> void:
	_enter("ch2_forest", "enter")
	events.item_collected.emit(&"gajapushpi", 5)
	events.encounter_cleared.emit(&"raiders_forest")
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	save.new_game()
	_check(save.load_slot() and _at() == "enter", "early_events: load")
	events.zone_entered.emit(&"matanga_forest")
	events.interacted.emit(&"tiger")
	_check(_at() == "offering", "both count after the load", _at())


func _live_progress() -> void:
	_enter("ch3_kishkindha", "tara")
	save.flags.record("live")
	events.item_collected.emit(&"mango", 2)
	events.dialogue_requested.emit(&"ch3_tara")
	dialogue.advance()


func _check_live(label: String, before: Dictionary) -> void:
	_check(quests.snapshot() == before and save.flags.contains("live"), label + ": quests and flags stay", quests.snapshot())
	_check(dialogue.active(), label + ": the open dialogue stays open")
	_check(save.checkpoint_id == &"live", label + ": the checkpoint stays", save.checkpoint_id)
	_hear_all()
	_check(_at() == "duel", label + ": and the talk can be finished", _at())


const BAD := [{"step": "nowhere"}, {"count": 1}, {"finished": true}, {"items": {"mango": -1}}, {"version": 2}, {"opened": 1}]


func _refused_falls_back() -> void:
	events.interacted.emit(&"sun_offering")
	save.checkpoint(&"older", Vector3.ZERO, 0.0)
	events.zone_entered.emit(&"great_branch")
	save.checkpoint(&"newer", Vector3.ZERO, 0.0)
	var good := _file()
	for patch: Dictionary in BAD:
		var bad := good.duplicate(true)
		bad.progress.quests.merge(patch, true)
		_write(_path(), bad)
		quests.jump_to("ch3_kishkindha", "tara")
		_check(save.load_slot() and _at() == "branch" and save.checkpoint_id == &"older", "backup for %s" % patch, _at())
	_check(save.save_now() and save.load_slot() and _at() == "branch", "saving goes on from the backup")


func _refused_twice() -> void:
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	var bad := _file()
	bad.progress.quests.step = "nowhere"
	_write(_path(1), bad)
	_write(_path(1) + ".bak", bad)
	_live_progress()
	save.checkpoint_id = &"live"
	var before: Dictionary = quests.snapshot()
	_news()
	_check(not save.load_slot(1), "both refused")
	await _settle()
	_check(steps.is_empty() and asked.is_empty(), "refused: nothing is announced", [steps, asked])
	_check_live("refused", before)
	bad.progress.erase("quests")
	_write(_path(1), bad)
	_check(not save.load_slot(1), "a save without quests is refused")


func _slots() -> void:
	_enter("ch2_forest", "flowers")
	events.item_collected.emit(&"gajapushpi", 2)
	events.encounter_cleared.emit(&"raiders_forest")
	_check(save.save_now(1), "slots: first journey")
	save.new_game()
	_hear_all()
	events.interacted.emit(&"sun_offering")
	_check(save.save_now(2), "slots: second journey")
	_check(save.load_slot(1) and quests.current().done == 2, "back in the first", quests.current())
	_check(save.load_slot(2) and _at() == "branch", "back in the second", _at())
	await _settle()
	var state: Dictionary = quests.snapshot()
	_check(state.items.is_empty() and state.count == 0, "without the first one's flowers", state)
	_check(save.flags.snapshot().facts == ["ch1/prayed"], "and flags", save.flags.snapshot().facts)
	# Two loads in one frame announce only the journey that stays.
	_news()
	_check(save.load_slot(1) and save.load_slot(2), "slots: two loads")
	await _settle()
	_check(steps == ["branch"], "only the last load is announced", steps)


func _new_game() -> void:
	_enter("ch2_forest", "flowers")
	events.item_collected.emit(&"gajapushpi", 4)
	events.encounter_cleared.emit(&"scouts")
	events.dialogue_requested.emit(&"ch1_vow")
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	_check(save.load_slot(), "new_game: load")
	_news()
	save.new_game()
	var state: Dictionary = quests.snapshot()
	_check(_at() == "pray" and state.items.is_empty() and save.flags.snapshot().facts.is_empty(), "starts clean", state)
	await _settle()
	_check(steps == ["pray"] and asked == ["ch1_wake"], "the load before it is not announced any more", [steps, asked])
	_check(finished.is_empty(), "the old dialogue is dropped, not finished", finished)
	_hear_all()
	events.interacted.emit(&"sun_offering")
	events.zone_entered.emit(&"great_branch")
	events.zone_entered.emit(&"rishyamuka_court")
	_check(_at() == "scouts", "the old fight does not count in the new journey", _at())


func _after_the_end() -> void:
	_enter("ch7_leap", "flight")
	events.story_event.emit(&"flight_done")
	save.new_game()
	_check(save.load_slot() and quests.progress().finished, "a finished game loads as finished")
	await _settle()
	_check(save.save_now() and _file().progress.quests.finished, "and saves as finished")
