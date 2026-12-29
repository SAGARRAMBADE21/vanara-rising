extends "res://tests/fixtures/quest_test.gd"
## The dialogue engine: lines, the queue, unknown ids, bad files.

var lines: Array[String] = []


func _initialize() -> void:
	await set_up()
	dialogue.line_shown.connect(func(speaker: String, text: String, mood: String) -> void: lines.append("%s|%s|%s" % [speaker, text, mood]))

	dialogue.advance()
	same(news(), [] as Array[String], "advance with nothing open does nothing")
	dialogue.play(&"ch1_wake")
	same(dialogue.active(), true, "open")
	same(lines, ["narrator|First line of ch1_wake.|calm"] as Array[String], "the first line is shown at once")
	dialogue.advance()
	same(lines.back(), "hanuman|Last line of ch1_wake.|", "a line without a mood")
	same(news(), [] as Array[String], "not closed before the last line was read")
	dialogue.advance()
	same(dialogue.active(), false, "closed")
	same(news(), ["closed ch1_wake", "finished ch1_wake"] as Array[String], "closed, then finished")

	# Requests over the event bus wait their turn. A second one for the same dialogue is not added.
	lines.clear()
	for id: StringName in [&"ch1_wake", &"ch1_vow", &"ch1_wake", &"ch1_vow", &"no_such_id", &"ch3_tara"]:
		events.dialogue_requested.emit(id)
	same(lines.size(), 1, "only the first is shown")
	news()
	listen()
	same(news(), ["closed ch1_wake", "finished ch1_wake", "closed ch1_vow", "finished ch1_vow",
		"closed no_such_id", "finished no_such_id", "closed ch3_tara", "finished ch3_tara"] as Array[String], "the queue in order")
	same(lines.size(), 6, "every line shown once")

	dialogue.play(&"no_such_id")
	same(dialogue.active(), false, "an unknown id does not stay open")
	same(news(), ["closed no_such_id", "finished no_such_id"] as Array[String], "an unknown id closes at once")
	dialogue.play(&"")
	same(news(), [] as Array[String], "an empty id is nothing")

	# A request made while one is closing comes after that one is finished.
	var again := func(id: StringName) -> void:
		if id == &"ch1_wake":
			dialogue.play(&"ch1_vow")
			same(dialogue.active(), false, "nothing opens before the old one is finished")
	dialogue.closed.connect(again)
	dialogue.play(&"ch1_wake")
	listen()
	same(news(), ["closed ch1_wake", "finished ch1_wake", "closed ch1_vow", "finished ch1_vow"] as Array[String], "a request while closing")
	dialogue.closed.disconnect(again)

	# An interface that skips from inside line_shown.
	var skip := func(_s: String, _t: String, _m: String) -> void: dialogue.advance()
	dialogue.line_shown.connect(skip)
	dialogue.play(&"ch1_wake")
	dialogue.play(&"ch1_vow")
	same(news(), ["closed ch1_wake", "finished ch1_wake", "closed ch1_vow", "finished ch1_vow"] as Array[String], "skipping at once")
	dialogue.line_shown.disconnect(skip)

	dialogue.play(&"ch1_wake")
	dialogue.play(&"ch1_vow")
	dialogue.clear()
	same(dialogue.active(), false, "clear closes")
	same(news(), ["closed ch1_wake"] as Array[String], "without saying it was heard, and without the queue")

	# A talk step whose dialogue is missing must not hold up the game.
	forget()
	same(dialogue.load_folder("res://tests/fixtures"), false, "a folder with something else in it")
	quests.jump_to("ch1_river", "strangers")
	events.dialogue_requested.emit(&"ch1_strangers")
	same(at(), "ch1_river/proof", "a missing dialogue completes its talk step")

	for bad: Variant in [null, [], "text", ["text"], [{"speaker": "nobody", "text": "a"}], [{"text": "a"}],
			[{"speaker": "rama"}], [{"speaker": "rama", "text": " "}], [{"speaker": "rama", "text": "a", "mood": 1}]]:
		same(dialogue.check_lines(bad) != "", true, "lines %s" % str(bad))
	for value: Variant in [null, true, 3, [], [1, 2], {}, {"a": 1}]:
		for field: String in ["speaker", "text", "mood"]:
			var line := {"speaker": "rama", "text": "a", "mood": "calm"}
			line[field] = value
			same(dialogue.check_lines([line]) != "", true, "%s = %s" % [field, value])
		same(dialogue.check_lines([value]) != "", true, "a line that is %s" % [value])
		same(dialogue.check_lines(value) != "", true, "lines that are %s" % [value])
	if DirAccess.dir_exists_absolute(dialogue.FOLDER):
		same(dialogue.load_folder(dialogue.FOLDER), true, "the real dialogue")
	finish("quest_dialogue")
