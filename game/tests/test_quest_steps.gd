extends "res://tests/fixtures/quest_test.gd"
## Every step type, counting, order of events and signals.


func _initialize() -> void:
	await set_up()
	_before_start()
	_types()
	_order_of_signals()
	_out_of_order()
	_collecting()
	_saved_at_once()
	_events_inside_signals()
	finish("quest_steps")


func _before_start() -> void:
	same(quests.current(), {}, "nothing is current before the start")
	same(quests.progress()["started"], false, "not started")
	send("interact", "sun_offering")
	same(at(), "", "events before the start move nothing")
	same(quests.jump_to("ch1_river", "nowhere"), false, "jump to an unknown step")
	same(at(), "", "a refused jump changes nothing")


func _types() -> void:
	for case: Array in [
		["ch1_river", "branch", "reach", "great_branch", "courtyard"],
		["ch1_river", "pray", "interact", "sun_offering", "branch"],
		["ch1_river", "scouts", "clear", "scouts", "strangers"],
		["ch1_river", "strangers", "talk", "ch1_strangers", "proof"],
		["ch1_river", "proof", "event", "rama_test", "vow"],
	]:
		forget()
		var here := "%s/%s" % [case[0], case[1]]
		same(quests.jump_to(case[0], case[1]), true, "jump to " + here)
		listen()
		for other: String in ["reach", "interact", "collect", "clear", "event", "talk"]:
			if other != case[2]:
				send(other, case[3])
		send(case[2], "something_else")
		same(at(), here, "%s ignores other events" % here)
		news()
		send(case[2], case[3])
		same(at(), "%s/%s" % [case[0], case[4]], "%s is completed by its event" % here)
		var after := news()
		send(case[2], case[3])
		same(at(), "%s/%s" % [case[0], case[4]], "%s is not completed twice" % here)
		same(after.filter(func(line: String) -> bool: return line.begins_with("step ")).size(), 1, "%s moves on once" % here)

	quests.jump_to("ch5_cave", "lamps")
	send("interact", "cave_lamp")
	send("interact", "cave_lamp")
	same(at(), "ch5_cave/lamps", "two of three lamps")
	same(quests.current()["done"], 2, "two lamps counted")
	send("interact", "cave_lamp")
	same(at(), "ch5_cave/watcher", "the third lamp completes")


func _order_of_signals() -> void:
	forget()
	dialogue.clear()
	news()
	quests.start()
	same(news(), ["start ch1_river", "mood dawn", "step ch1_river/pray", "ask ch1_wake"] as Array[String], "signals at the start")
	listen()
	quests.jump_to("ch1_river", "vow")
	news()
	# Whoever saves on chapter_completed must find the next step in the snapshot.
	var seen: Array = []
	var look := func(_c: StringName) -> void: seen.append(quests.snapshot()["step"])
	events.chapter_completed.connect(look)
	send("interact", "vow_fire")
	same(news(), ["flag ch1/vow", "ask ch1_vow", "end ch1_river", "start ch2_forest", "mood forest",
		"step ch2_forest/enter", "ask ch2_after_first_duel"] as Array[String], "signals at the end of a chapter")
	same(seen, ["enter"], "the snapshot at chapter_completed")
	listen()
	quests.jump_to("ch7_leap", "flight")
	listen()
	send("event", "flight_done")
	same(seen.back(), "", "no step after the end")
	same(quests.progress()["finished"], true, "finished")
	same(quests.current(), {}, "nothing is current after the end")
	news()
	send("event", "flight_done")
	send("clear", "late_fight")
	same(news(), ["flag encounter/late_fight"] as Array[String], "after the end only fights are remembered")
	events.chapter_completed.disconnect(look)
	listen()


func _out_of_order() -> void:
	forget()
	quests.start()
	listen()
	send("reach", "great_branch")
	send("event", "rama_test")
	send("interact", "vow_fire")
	send("talk", "ch1_strangers")
	same(at(), "ch1_river/pray", "later steps do not count early")
	news()
	send("clear", "scouts")
	send("clear", "scouts")
	same(news(), ["flag encounter/scouts"] as Array[String], "an early fight is remembered, once")
	send("interact", "sun_offering")
	send("reach", "great_branch")
	news()
	send("reach", "rishyamuka_court")
	same(at(), "ch1_river/strangers", "the fight already won is passed at once")
	same(news(), ["flag ch1/courtyard", "step ch1_river/scouts", "flag ch1/scouts", "step ch1_river/strangers"] as Array[String],
		"the passed step is still announced and recorded")


func _collecting() -> void:
	forget()
	quests.start()
	quests.jump_to("ch2_forest", "tiger")
	send("collect", "gajapushpi")
	send("collect", "gajapushpi")
	send("collect", "mango")
	events.item_collected.emit(&"gajapushpi", 0)
	events.item_collected.emit(&"gajapushpi", -4)
	send("interact", "tiger")
	same(at(), "ch2_forest/flowers", "two flowers are not enough")
	same(quests.current()["done"], 2, "flowers picked early count")
	events.item_collected.emit(&"gajapushpi", 10)
	same(at(), "ch2_forest/raiders", "more than enough flowers complete the step")
	quests.jump_to("ch2_forest", "flowers")
	same(at(), "ch2_forest/raiders", "seven were left, five of them pay for a second round")
	quests.jump_to("ch2_forest", "flowers")
	same(quests.current()["done"], 2, "used flowers are not counted again")


## What a listener finds in a snapshot made while a step is being announced.
func _saved_at_once() -> void:
	forget()
	quests.start()
	quests.jump_to("ch1_river", "vow")
	var saved: Array = []
	var world := func(key: String) -> void:
		if key == "ch1/vow":
			send("collect", "mango")
			send("clear", "ambush")
	var keep := func(_c: StringName) -> void: saved.append([quests.snapshot()["items"].get("mango", 0), save.flags.contains("encounter/ambush")])
	events.flag_recorded.connect(world)
	events.chapter_completed.connect(keep)
	send("interact", "vow_fire")
	events.flag_recorded.disconnect(world)
	events.chapter_completed.disconnect(keep)
	same(saved, [[1, true]], "an item and a fight that answer the last flag are in the save")
	same(at(), "ch2_forest/enter", "and move nothing on")
	listen()


func _events_inside_signals() -> void:
	forget()
	quests.jump_to("ch1_river", "vow")
	news()
	# The world answers a step at once, from inside the signal that announces it.
	var eager := func(_c: StringName, step: StringName, _t: String) -> void:
		if step == &"enter":
			send("reach", "matanga_forest")
	events.quest_step_changed.connect(eager)
	send("interact", "vow_fire")
	events.quest_step_changed.disconnect(eager)
	same(at(), "ch2_forest/tiger", "an answer from inside a signal counts")
	same(news(), ["flag ch1/vow", "ask ch1_vow", "end ch1_river", "start ch2_forest", "mood forest", "step ch2_forest/enter",
		"ask ch2_after_first_duel", "flag ch2/enter", "step ch2_forest/tiger"] as Array[String], "and the signals stay in order")
	listen()

	# Two answers to one step from inside its signal: the second one is not for the step after it.
	quests.jump_to("ch1_river", "pray")
	var both := func(_c: StringName, step: StringName, _t: String) -> void:
		if step == &"branch":
			send("reach", "great_branch")
			send("reach", "rishyamuka_court")
	events.quest_step_changed.connect(both)
	send("interact", "sun_offering")
	events.quest_step_changed.disconnect(both)
	same(at(), "ch1_river/courtyard", "an event is judged by the step it came in")
