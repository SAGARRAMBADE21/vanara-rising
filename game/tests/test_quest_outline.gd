extends "res://tests/fixtures/quest_test.gd"
## The whole outline with simulated events, with a snapshot and a restore through JSON at every step.


func _initialize() -> void:
	await set_up()
	var outline := _read_outline()
	same(outline.size(), 41, "steps in docs/outline.md")
	forget()
	news()
	quests.start()
	for i in outline.size():
		var row: Dictionary = outline[i]
		var here := "%s/%s" % [row["chapter"], row["id"]]
		listen()
		same(at(), here, "step %d" % i)
		var step: Dictionary = quests.current()
		same([step["type"], step["target"], step["count"]], [row["type"], row["target"], row["count"]], "%s is as in the outline" % here)
		for later: Dictionary in outline.slice(i + 1):
			if later["type"] in ["reach", "interact", "event"] and later["target"] != row["target"]:
				send(later["type"], later["target"])
		for n: int in row["count"]:
			same(at(), here, "%s waits for event %d" % [here, n + 1])
			var facts: Variant = through_json(save.flags.snapshot())
			var state: Variant = through_json(quests.snapshot())
			forget()
			same(save.flags.restore(facts) and quests.restore(state), true, "%s restores" % here)
			await process_frame
			send(row["type"], row["target"])
	listen()
	same(at(), "", "nothing left to do")
	same(quests.progress(), {"started": true, "finished": true, "steps_done": 41, "steps_total": 41}, "progress at the end")

	var log := news()
	same(log.count("game completed"), 1, "the game is completed once")
	for chapter: Dictionary in quests.chapters():
		same(log.count("start %s" % chapter["id"]), 1, "%s starts once" % chapter["id"])
		same(log.count("end %s" % chapter["id"]), 1, "%s ends once" % chapter["id"])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(QUESTS))
	for chapter: Dictionary in data["chapters"]:
		for step: Dictionary in chapter["steps"]:
			for flag: String in step["flags"]:
				same(log.count("flag " + flag), 1, "%s is recorded once" % flag)
			for key: String in ["start_dialogue", "end_dialogue"]:
				if step[key] != "":
					same(log.count("finished %s" % step[key]), 1, "%s is heard once" % step[key])
			if step["type"] == "clear":
				same(log.count("flag encounter/%s" % step["target"]), 1, "%s is won once" % step["target"])
	finish("quest_outline")


## Rows such as "| `flowers` | collect ×5 | `gajapushpi` | |" under a heading "### `ch2_forest`: …".
func _read_outline() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var chapter := ""
	var path := ProjectSettings.globalize_path("res://").path_join("../docs/outline.md")
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("### `"):
			chapter = line.get_slice("`", 1)
		elif line.begins_with("| `"):
			var cells := line.split("|")
			var type := cells[2].strip_edges().split(" ×")
			rows.append({"chapter": chapter, "id": cells[1].get_slice("`", 1), "type": type[0],
				"count": int(type[1]) if type.size() > 1 else 1, "target": cells[3].get_slice("`", 1)})
	return rows
