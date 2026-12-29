extends "res://tests/fixtures/quest_test.gd"
## Snapshots, bad snapshots, bad quest data, and what the journal reads.

const JUNK: Array = [null, true, 3, [], [1, 2], {}, {"a": 1}]


func _initialize() -> void:
	await set_up()
	await _round_trips()
	await _unheard()
	await _announce()
	await _bad_snapshots()
	_bad_data()
	_journal()
	finish("quest_state")


func _round_trips() -> void:
	var empty: Dictionary = quests.snapshot()
	forget()
	quests.jump_to("ch2_forest", "flowers")
	for n in 3:
		send("collect", "gajapushpi")
	var three: Variant = through_json(quests.snapshot())
	quests.start()
	same(quests.restore(three), true, "a snapshot that went through JSON is accepted")
	same(at(), "ch2_forest/flowers", "back at the flowers")
	same(quests.current()["done"], 3, "three flowers kept")
	news()
	await process_frame
	same(news(), ["step ch2_forest/flowers"] as Array[String], "the step is announced after the load, without a chapter card")
	send("collect", "gajapushpi")
	same(at(), "ch2_forest/flowers", "four flowers")
	send("collect", "gajapushpi")
	same(at(), "ch2_forest/raiders", "the fifth completes")

	quests.jump_to("ch5_cave", "lamps")
	send("interact", "cave_lamp")
	quests.restore(through_json(quests.snapshot()))
	send("interact", "cave_lamp")
	send("interact", "cave_lamp")
	same(at(), "ch5_cave/watcher", "lamps count on across a load")

	# A start dialogue comes back until it has been heard to the end.
	quests.start()
	dialogue.advance()
	quests.restore(through_json(quests.snapshot()))
	same(dialogue.active(), false, "a load closes the open dialogue")
	news()
	await process_frame
	same(news(), ["mood dawn", "step ch1_river/pray", "ask ch1_wake"] as Array[String], "the unheard dialogue is asked for again")
	listen()
	quests.restore(through_json(quests.snapshot()))
	news()
	await process_frame
	same(news(), ["mood dawn", "step ch1_river/pray"] as Array[String], "the heard one is not")

	# An event in the same frame as the load must not double the announcement.
	quests.restore(through_json(quests.snapshot()))
	news()
	send("interact", "sun_offering")
	await process_frame
	same(news(), ["flag ch1/prayed", "step ch1_river/branch"] as Array[String], "an event straight after a load")

	# The fight was won, the save was written before the step moved on.
	quests.jump_to("ch1_river", "scouts")
	var before: Variant = through_json(quests.snapshot())
	save.flags.record("encounter/scouts")
	quests.restore(before)
	await process_frame
	same(at(), "ch1_river/strangers", "a fight already recorded is not asked for again")

	quests.jump_to("ch7_leap", "flight")
	listen()
	send("event", "flight_done")
	listen()
	var ended: Variant = through_json(quests.snapshot())
	quests.start()
	same(quests.restore(ended), true, "the end of the game can be restored")
	news()
	await process_frame
	same(news(), [] as Array[String], "the end is not celebrated twice")
	same(quests.progress()["finished"], true, "still finished")
	for idle: Dictionary in [ended, through_json(empty)]:
		idle = idle.duplicate()
		idle["count"] = 1
		same(quests.can_restore(idle), false, "nothing is counted without a running step")
	same(quests.restore(through_json(empty)), true, "a snapshot from before the start")
	same(quests.progress()["started"], false, "is not started")


## End dialogues come back until they have been heard to the end.
func _unheard() -> void:
	forget()
	quests.start()
	listen()
	quests.jump_to("ch1_river", "vow")
	send("interact", "vow_fire")
	var saved: Dictionary = through_json(quests.snapshot())
	same(saved["unheard"], ["ch1_vow"], "the snapshot names the end dialogue")
	dialogue.advance()
	dialogue.advance()
	same(quests.snapshot()["unheard"].is_empty(), true, "heard to the end")
	quests.restore(saved)
	news()
	await process_frame
	same(news(), ["ask ch1_vow", "mood forest", "step ch2_forest/enter", "ask ch2_after_first_duel"] as Array[String],
		"the end dialogue comes back before the next start dialogue")
	listen()
	same(news(), ["closed ch1_vow", "finished ch1_vow", "closed ch2_after_first_duel", "finished ch2_after_first_duel"] as Array[String],
		"both are heard, in order")

	quests.restore(saved)
	news()
	send("reach", "matanga_forest")
	await process_frame
	same(news(), ["flag ch2/enter", "step ch2_forest/tiger", "ask ch1_vow"] as Array[String], "not lost when the step ends in the frame of the load")
	listen()

	# What is asked for in the frame of the load comes after the restored end dialogue.
	quests.jump_to("ch4_muster", "rally")
	send("event", "army_rally")
	var rally: Dictionary = through_json(quests.snapshot())
	for early: String in ["quest", "world"]:
		quests.restore(rally)
		news()
		quests.announce()
		if early == "quest":
			send("reach", "cave_mouth")
		else:
			events.dialogue_requested.emit(&"ch5_mouth")
		same(dialogue.active(), false, "nothing is shown in the frame of the load")
		await process_frame
		listen()
		var order := news().filter(func(line: String) -> bool: return line.begins_with("finished "))
		same(order, ["finished ch4_rally", "finished ch5_mouth"], "the end of chapter four comes first, asked by the " + early)
	quests.restore(rally)
	quests.start()
	same(quests.snapshot()["unheard"].is_empty(), true, "a new journey owes nothing")
	same(dialogue.active(), true, "and starts to speak at once")
	news()
	await process_frame
	same(news(), [] as Array[String], "the load before it says nothing more")

	var old := saved.duplicate(true)
	old.erase("unheard")
	same(quests.restore(old), true, "a snapshot from before there was an unheard list")
	news()
	await process_frame
	same(news(), ["mood forest", "step ch2_forest/enter", "ask ch2_after_first_duel"] as Array[String], "loads as it did")

	listen()
	quests.jump_to("ch7_leap", "flight")
	listen()
	send("event", "flight_done")
	quests.restore(through_json(quests.snapshot()))
	news()
	await process_frame
	same(news(), ["ask ch7_end"] as Array[String], "the last dialogue comes back after the end too, without completing again")
	listen()


## A scene built after a load or a new game asks to hear it again.
func _announce() -> void:
	var shown: Array[String] = []
	var note := func(_s: String, text: String, _m: String) -> void: shown.append(text)
	# The scene is built while the restored step is being announced, on its first line.
	forget()
	quests.jump_to("ch1_river", "vow")
	send("interact", "vow_fire")
	quests.restore(through_json(quests.snapshot()))
	dialogue.line_shown.connect(func(_s: String, _t: String, _m: String) -> void:
		dialogue.line_shown.connect(note)
		news()
		quests.announce(), CONNECT_ONE_SHOT)
	await process_frame
	same(shown, ["First line of ch1_vow."] as Array[String], "a scene built on the first line hears it")
	same(news(), ["mood forest", "step ch2_forest/enter"] as Array[String], "with the mood and the step")
	dialogue.line_shown.disconnect(note)
	shown.clear()
	listen()

	quests.start()
	dialogue.advance()
	news()
	dialogue.line_shown.connect(note)
	var before: Dictionary = quests.snapshot()
	quests.announce()
	same(news(), ["mood dawn", "step ch1_river/pray"] as Array[String], "mood and step, no chapter card and no new request")
	same(shown, ["Last line of ch1_wake."] as Array[String], "the open line, not the first one")
	same(quests.snapshot(), before, "nothing moved")
	listen()
	shown.clear()
	news()
	quests.announce()
	same(shown.is_empty(), true, "no line when no dialogue is open")
	same(news(), ["mood dawn", "step ch1_river/pray"] as Array[String], "a heard dialogue is not asked for again")

	quests.restore(through_json(before))
	news()
	quests.announce()
	same(news(), [] as Array[String], "in the frame of a load it waits")
	await process_frame
	same(news(), ["mood dawn", "step ch1_river/pray", "ask ch1_wake"] as Array[String], "so that all is announced once")
	listen()

	quests.jump_to("ch1_river", "scouts")
	save.flags.record("encounter/scouts")
	news()
	quests.announce()
	same(at(), "ch1_river/scouts", "it does not finish a step")
	same(news(), ["step ch1_river/scouts"] as Array[String], "not even one that is ready to finish")

	quests.jump_to("ch7_leap", "flight")
	listen()
	send("event", "flight_done")
	listen()
	news()
	quests.announce()
	same(news(), [] as Array[String], "nothing to announce after the end")
	dialogue.line_shown.disconnect(note)


func _bad_snapshots() -> void:
	quests.jump_to("ch2_forest", "flowers")
	send("collect", "gajapushpi")
	await process_frame
	var good: Dictionary = quests.snapshot()
	var bad: Array = [null, 4, "text", [], {}]
	for change: Array in [
		["version", 2], ["version", 1.5], ["version", "1"], ["chapter", "ch9"], ["chapter", 1], ["chapter", ""],
		["step", "nowhere"], ["step", ""], ["step", null], ["count", -1], ["count", 0.5], ["count", "2"], ["count", INF], ["count", NAN], ["count", 1],
		["opened", 1], ["finished", "no"], ["finished", true], ["items", []], ["items", {"gajapushpi": -1}],
		["items", {"gajapushpi": "3"}], ["items", {"gajapushpi": 1e300}], ["items", {3: 1}], ["unheard", [1]], ["unheard", [""]],
	]:
		var copy := good.duplicate(true)
		copy[change[0]] = change[1]
		bad.append(copy)
	for key: String in good:
		if key == "unheard":
			continue
		var copy := good.duplicate(true)
		copy.erase(key)
		bad.append(copy)
	news()
	for value: Variant in bad:
		same(quests.can_restore(value), false, "can_restore %s" % str(value))
		same(quests.restore(value), false, "restore %s" % str(value))
	await process_frame
	same(quests.snapshot(), good, "live progress is untouched")
	same(news(), [] as Array[String], "and nothing is announced")
	same(quests.can_restore(good), true, "the good one is good")
	for field: String in good:
		for value: Variant in JUNK:
			if typeof(value) != typeof(good[field]):
				var copy := good.duplicate(true)
				copy[field] = value
				same(quests.can_restore(copy), false, "%s = %s in a snapshot" % [field, value])

	for case: Array in [["ch1_river", "branch", 1], ["ch1_river", "pray", 1], ["ch1_river", "strangers", 1],
			["ch1_river", "proof", 1], ["ch1_river", "scouts", 1], ["ch5_cave", "lamps", 3]]:
		quests.jump_to(case[0], case[1])
		var full: Dictionary = quests.snapshot()
		full["count"] = case[2]
		same(quests.can_restore(full), false, "%s can't be running with a count of %d" % [case[1], case[2]])
		full["count"] = case[2] - 1
		same(quests.can_restore(full), true, "%s can with one less" % case[1])

	# Only what can really be waiting there: end dialogues of earlier steps, once, in order.
	for case: Array in [
		["ch1_river", "strangers", ["ch1_strangers"], false], ["ch1_river", "vow", ["ch1_vow"], false],
		["ch1_river", "strangers", ["no_such_id"], false], ["ch1_river", "strangers", ["ch1_wake"], false],
		["ch2_forest", "enter", ["ch1_vow"], true], ["ch2_forest", "enter", ["ch1_vow", "ch1_vow"], false],
		["ch3_kishkindha", "feast", ["ch1_vow", "ch3_gate"], true], ["ch3_kishkindha", "feast", ["ch3_gate", "ch1_vow"], false],
		["ch3_kishkindha", "feast", ["ch3_crown"], false],
	]:
		quests.jump_to(case[0], case[1])
		var waiting: Dictionary = quests.snapshot()
		waiting["unheard"] = case[2]
		same(quests.can_restore(through_json(waiting)), case[3], "%s waiting at %s" % [case[2], case[1]])
	var nowhere := {"version": 1, "chapter": "", "step": "", "count": 0, "opened": false, "items": {}, "finished": false, "unheard": ["ch7_end"]}
	same(quests.can_restore(nowhere), false, "nothing waits before the start")
	nowhere["finished"] = true
	same(quests.can_restore(nowhere), true, "the last dialogue can wait after the end")

	# Flowers picked early: the save at the end of the step before already holds enough of them.
	forget()
	quests.jump_to("ch2_forest", "tiger")
	events.item_collected.emit(&"gajapushpi", 5)
	var saved: Array = []
	var keep := func(_c: StringName, step: StringName, _t: String) -> void:
		if step == &"flowers":
			saved.append(through_json(quests.snapshot()))
	events.quest_step_changed.connect(keep)
	send("interact", "tiger")
	events.quest_step_changed.disconnect(keep)
	same(quests.restore(saved[0]), true, "enough items on a collect step are possible")
	await process_frame
	same(at(), "ch2_forest/raiders", "and complete it after the load")


func _bad_data() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(QUESTS))
	same(quests.check(good).size(), 0, "the fixture has no faults")
	for value: Variant in [null, [], {}, {"version": 1}, {"version": 1, "chapters": []}, {"version": 1, "chapters": [4]}]:
		same(quests.check(value).is_empty(), false, "check %s" % str(value))
	for change: Array in [
		["id", ""], ["id", "branch"], ["id", null], ["type", "dance"], ["type", null], ["text", ""], ["target", ""], ["target", 3],
		["count", 0], ["count", 1.5], ["count", "1"], ["mood", 1], ["marker", null], ["end_dialogue", []], ["flags", "x"], ["flags", [""]], ["flags", [1]],
	]:
		var copy := good.duplicate(true)
		copy["chapters"][0]["steps"][0][change[0]] = change[1]
		same(quests.check(copy).size(), 1, "one fault for %s = %s" % change)
	var twice := good.duplicate(true)
	twice["chapters"][1]["id"] = "ch1_river"
	same(quests.check(twice).size(), 1, "a chapter id used twice")
	var fights := good.duplicate(true)
	fights["chapters"][0]["steps"][3]["count"] = 2
	same(quests.check(fights).size(), 1, "an encounter can't be cleared twice")

	for value: Variant in JUNK:
		for field: String in ["id", "type", "text", "target", "count", "marker", "mood", "start_dialogue", "end_dialogue", "flags"]:
			if (value is int and field == "count") or (field == "flags" and value is Array and value.is_empty()):
				continue
			var copy := good.duplicate(true)
			copy["chapters"][0]["steps"][0][field] = value
			same(quests.check(copy).size(), 1, "step %s = %s" % [field, value])
		for field: String in ["id", "title", "steps"]:
			var copy := good.duplicate(true)
			copy["chapters"][0][field] = value
			same(quests.check(copy).is_empty(), false, "chapter %s = %s" % [field, value])
		for field: String in ["version", "chapters"]:
			var copy := good.duplicate(true)
			copy[field] = value
			same(quests.check(copy).is_empty(), false, "%s = %s" % [field, value])

	var here := at()
	same(quests.load_data("res://project.godot"), false, "a file that is not JSON is refused")
	same(at(), here, "and the old quests stay")
	if FileAccess.file_exists(quests.SOURCE):
		same("\n".join(quests.check(JSON.parse_string(FileAccess.get_file_as_string(quests.SOURCE)))), "", "the real quests.json")


func _journal() -> void:
	quests.jump_to("ch2_forest", "tiger")
	var list: Array = quests.chapters()
	same(list.size(), 7, "seven chapters")
	same(list.slice(0, 3).map(func(c: Dictionary) -> String: return c["state"]), ["done", "current", "ahead"], "chapter states")
	same(list[1]["steps"].map(func(s: Dictionary) -> String: return s["state"]), ["done", "current", "ahead", "ahead", "ahead"], "step states")
	same(list[0]["steps"].all(func(s: Dictionary) -> bool: return s["state"] == "done"), true, "all of chapter one is done")
	same(quests.progress(), {"started": true, "finished": false, "steps_done": 8, "steps_total": 41}, "progress")
	quests.current()["flags"].append("changed")
	same(quests.current()["flags"], ["ch2/tiger"], "current() hands out a copy")
