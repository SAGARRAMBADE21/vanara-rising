extends "res://tests/fixtures/quest_test.gd"


func _initialize() -> void:
	await set_up()
	_early_event()
	await _impossible_progress()
	_bad_field_types()
	finish("quest_review")


func _early_event() -> void:
	forget()
	quests.jump_to("ch1_river", "scouts")
	# An encounter listener finishes a dialogue before its talk step has begun.
	var on_flag := func(key: String) -> void:
		if key == "encounter/scouts" and at() == "ch1_river/scouts":
			send("talk", "ch1_strangers")
	events.flag_recorded.connect(on_flag)
	send("clear", "scouts")
	events.flag_recorded.disconnect(on_flag)
	same(at(), "ch1_river/strangers", "dialogue finished during scouts does not count early")
	send("talk", "ch1_strangers")
	same(at(), "ch1_river/proof", "dialogue finished on the talk step counts")


func _impossible_progress() -> void:
	forget()
	quests.jump_to("ch7_leap", "flight")
	listen()
	var corrupt: Dictionary = through_json(quests.snapshot())
	corrupt["count"] = 2
	news()
	same(quests.can_restore(corrupt), false, "refuse more flight events than the step allows")
	same(quests.restore(corrupt), false, "reject impossible progress on restore")
	await process_frame
	same(at(), "ch7_leap/flight", "still waiting for flight_done")
	same(heard.count("game completed"), 0, "loading corrupt progress cannot finish the game")


func _bad_field_types() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(QUESTS))
	data["chapters"][0]["steps"][0]["type"] = []
	same(quests.check(data).is_empty(), false, "reject an array as the step type")
	same(dialogue.check_lines([{"speaker": [], "text": "Hello"}]) != "", true, "reject an array as the speaker")
