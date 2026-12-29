extends "res://tests/test_quest_outline.gd"
## Reuse the outline reader and event helpers, leaving the autoloads on the real story.
## Each child exits before the next one loads the same slot.

const FOLDER := "user://test_quest_relaunch_"
const STOPS := [0, 9, 25, 41, 41] # Three flowers, end of chapter four, ending, reload ending.
# Each autosave at a chapter's end comes before its last dialogue is heard, so the next process plays that first.
const UNHEARD: Array[String] = ["", "", "ch4_rally", "ch7_end"]


class Gate extends Node:
	var opened := false

	func save_key() -> String:
		return "forest_gate"

	func snapshot() -> bool:
		return opened

	func restore(value: Variant) -> bool:
		if not value is bool:
			return false
		opened = value
		return true


var gate: Gate
var flowers: Node
var steps: Array[String] = []
var endings: Array[String] = []
var completions := 0
var lines: Array = []
var finished: Array[String] = []


func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_children()
		return

	var phase := int(args[0])
	save.folder = FOLDER + args[1]
	events = root.get_node("Events")
	quests = root.get_node("Quests")
	dialogue = root.get_node("Dialogue")
	events.quest_step_changed.connect(func(c: StringName, s: StringName, _t: String) -> void: steps.append("%s/%s" % [c, s]))
	events.chapter_completed.connect(func(c: StringName) -> void: endings.append(String(c)))
	events.game_completed.connect(func() -> void: completions += 1)
	events.dialogue_finished.connect(func(id: StringName) -> void: finished.append(String(id)))
	dialogue.line_shown.connect(func(s: String, t: String, m: String) -> void: lines.append([s, t, m]))

	same(quests.progress().started, false, "fresh process")
	if phase == 0:
		save.new_game()
	else:
		same(save.load_slot(), true, "load slot zero before rebuilding")
	_rebuild(phase)
	await process_frame
	_play(phase)
	await process_frame
	same(completions, 1 if phase == 2 else 0, "game_completed only during flight_done")
	if not faults:
		print("phase ", phase, " pid ", OS.get_process_id(), " steps done ", quests.progress().steps_done,
			" lines ", lines.size(), " game_completed ", completions, " checks ", checks)
	quit(1 if faults else 0)


func _run_children() -> void:
	var id := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	save.folder = FOLDER + id
	for phase in STOPS.size() - 1:
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), [
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/test_quest_relaunch.gd", "--", str(phase), id,
		], output, true)
		var log := "\n".join(output)
		var summary := ""
		for line in log.split("\n"):
			if line.begins_with("phase %d pid " % phase):
				summary = line
		if code != 0 or summary.is_empty() or "ERROR:" in log or "SCRIPT ERROR" in log:
			print("FAIL phase ", phase, " exited ", code, "\n", log)
			faults += 1
			break
		print(summary)
		checks += int(summary.get_slice("checks ", 1))
	save.delete_slot(0)
	DirAccess.remove_absolute(save.folder)
	if not faults:
		print("OK quest_relaunch ", checks)
	quit(1 if faults else 0)


func _rebuild(phase: int) -> void:
	gate = Gate.new()
	gate.add_to_group("saved")
	root.add_child(gate)
	same(gate.opened, phase != 0, "gate restored into a fresh node")
	flowers = Node.new()
	root.add_child(flowers)
	var picked: int = [0, 3, 5, 5][phase]
	for i in 5:
		var key := "flower_%d" % i
		if not save.flags.contains(key):
			var flower := Node.new()
			flower.name = key
			flowers.add_child(flower)
		same(flowers.has_node(key), i >= picked, "placed pickup " + key)


func _play(phase: int) -> void:
	var outline := _read_outline()
	same(outline.size(), 41, "outline length")
	var first: int = STOPS[phase]
	var stop: int = STOPS[phase + 1]
	var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json"))
	var data: Array = []
	var scripts := {}
	for chapter: Dictionary in story.chapters:
		data.append_array(chapter.steps)
		scripts.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogue/%s.json" % chapter.id)))

	var expected_steps: Array[String] = []
	var expected_endings: Array[String] = []
	var expected_dialogue: Array[String] = []
	if UNHEARD[phase] != "":
		expected_dialogue.append(UNHEARD[phase])
	same(quests.progress().steps_done, first, "resume at the saved step")
	for i in range(first, mini(stop + 1, outline.size())):
		var row: Dictionary = outline[i]
		var here := "%s/%s" % [row.chapter, row.id]
		expected_steps.append(here)
		listen()
		same(at(), here, "step %d" % i)
		if faults:
			return
		var step: Dictionary = quests.current()
		same([step.type, step.target, step.count], [row.type, row.target, row.count], here + " matches outline")
		if data[i].start_dialogue != "":
			expected_dialogue.append(data[i].start_dialogue)
		var initial := 3 if i == first and phase == 1 else 0
		same(step.done, initial, here + " initial count")
		if i == stop and phase == 1:
			break # Chapter four autosaved before the first cave event.
		var limit: int = 3 if i == stop else row.count
		for n in range(initial, limit):
			same(at(), here, here + " still waiting")
			same(quests.current().done, n, here + " count")
			if row.type == "collect":
				var key := "flower_%d" % n
				same(save.flags.record(key), true, "first pickup " + key)
				flowers.get_node(key).free()
			if row.id == "tiger":
				gate.opened = true
			send(row.type, row.target)
		if i == stop:
			same(at(), "ch2_forest/flowers", "save during collection")
			same(quests.current().done, 3, "three flowers before quitting")
			same(save.save_now(), true, "manual save")
			break
		if row.type == "talk":
			expected_dialogue.append(row.target)
		if data[i].end_dialogue != "":
			expected_dialogue.append(data[i].end_dialogue)
		if i + 1 == outline.size() or outline[i + 1].chapter != row.chapter:
			expected_endings.append(row.chapter)
	listen()
	if stop == outline.size():
		same(completions, 1 if phase == 2 else 0, "completion before duplicate event")
		same(at(), "", "no step after the end")
		same(quests.progress().finished, true, "finished")
		send("event", "flight_done")
	same(steps, expected_steps, "step announcements including one on each running restore")
	same(endings, expected_endings, "chapter completions")
	same(finished, expected_dialogue, "dialogues in story order")
	var expected_lines: Array = []
	for id in expected_dialogue:
		for line: Dictionary in scripts[id]:
			expected_lines.append([line.speaker, line.text, line.get("mood", "")])
	same(lines, expected_lines, "each real line shown once, in order")
	for i in data.size():
		for flag: String in data[i].flags:
			same(save.flags.contains(flag), i < stop, "progress flag " + flag)
