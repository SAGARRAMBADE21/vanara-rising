extends "res://tests/places_stage.gd"
## A robot that only teleports and uses things finishes every step in order, then once more with a
## save and a load inside every step. Real places when places.json is there, else a made-up row.

var real := FileAccess.file_exists("res://data/places.json")
var steps: Array[Dictionary] = []


func _initialize() -> void:
	await process_frame
	set_stage()
	for chapter: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json")).chapters:
		for step: Dictionary in chapter.steps:
			step.chapter = chapter.id
			steps.append(step)
	if real:
		world = Node3D.new()
		world.set_script(load("res://tests/places_land.gd"))
		root.add_child(world)
		world.build()
	else:
		world = Fakes.FlatWorld.new()
		root.add_child(world)
		list = _row()
		fights = _fights()
	await _play(false)
	_check_counts()
	await _play(true)
	finish("places_flow" if real else "places_flow (made-up places)")


func _play(reload: bool) -> void:
	save.new_game()
	build(Vector3(0, 500, 0))
	for i in steps.size():
		var step := steps[i]
		var after: String = steps[i + 1].id if i + 1 < steps.size() else ""
		await ticks(2)
		check(step_id() == step.id, "%s is next, not %s" % [step.id, step_id()])
		if step_id() != step.id:
			return
		var units := 0
		if reload:
			units = 1 if int(step.count) > 1 else 0
			for n in units:
				await _unit(step)
			save_game()
			var stood := player.position
			for n in int(step.count) - units:
				await _unit(step)
			check(step_id() == after, "%s ends before the load" % step.id)
			await load_game(stood)
			check(step_id() == step.id and quests.current().done == units, "%s is back after the load" % step.id)
		for n in range(units, int(step.count)):
			check(step_id() == step.id, "%s is not over after %d of %d" % [step.id, n, step.count])
			await _unit(step)
		check(step_id() == after, "%s/%s can be finished%s" % [step.chapter, step.id, " after a load" if reload else ""])
		check(player.control, "%s gives control back" % step.id)
	check(quests.progress().finished, "the story ends")


## One use, one item, one fight, one arrival.
func _unit(step: Dictionary) -> void:
	close_dialogue()
	var before := _state()
	if step.marker != "":
		var at: Vector3 = places.marker_position(StringName(step.marker))
		check(at != Vector3.ZERO, "marker %s is known" % step.marker)
		await go(at)
	match step.type:
		"interact", "talk":
			check(use(step.target), "%s: %s is there to use" % [step.id, step.target])
		"clear":
			if step.target == "vali_duel":
				events.story_event.emit(&"vali_arrow")
				await ticks(10)
			events.encounter_cleared.emit(StringName(step.target))
		"event":
			if step.target == "flight_done":
				events.story_event.emit(&"flight_done")
	for i in 400:
		if _state() != before:
			break
		await physics_frame
		close_dialogue()
	await ticks(3)
	close_dialogue()


func _state() -> Array:
	return [step_id(), quests.current().get("done", 0)]


func _check_counts() -> void:
	for step: Dictionary in steps:
		var kind: String = {"interact": "used", "collect": "item", "talk": "talk", "event": "film"}.get(step.type, "")
		if kind != "" and step.target != "flight_done":
			check(times("%s/%s" % [kind, step.target]) == int(step.count), "%s happens %d times, not %d" % [step.target, step.count, times("%s/%s" % [kind, step.target])])
	check(times("film/flight_done") == 0, "the flight asks for no cinematic")
	check(times("film/vali_arrow") == 1, "the duel ends with one cinematic")


func _fights() -> Array:
	var made := []
	for i in steps.size():
		if steps[i].type == "clear":
			made.append({"id": steps[i].target, "position": [i * 100 + 100, 10, 0]})
	return made


func _row() -> Array:
	var made := []
	for i in steps.size():
		var step: Dictionary = steps[i]
		var entry := {"id": step.target, "at": [i * 100 + 100, 0], "chapter": step.chapter, "steps": [step.id]}
		match step.type:
			"reach": entry.merge({"type": "zone", "radius": 12})
			"interact": entry.merge({"type": "interact", "prompt": "Use", "prop": "none", "hold": 0.2, "anim": "pray"})
			"talk": entry.merge({"type": "talk", "dialogue": step.target, "people": [{"model": "rama", "anim": "idle", "yaw": 90, "offset": [2, 0]}]})
			"collect": entry.merge({"type": "collect", "item": step.target, "radius": 1.5, "spots": range(6).map(func(n: int) -> Array: return [i * 100 + 100 + n * 5, 0])})
			"event": entry.merge({"type": "cinematic", "cinematic": step.target, "radius": 10, "marker": [step.marker]})
			_: continue
		if step.target == "flight_done":
			continue
		if step.target in ["vow_fire", "cave_gate", "leap_stone"]:
			entry.cinematic = "extra_" + step.target
		if int(step.count) > 1 and step.type == "interact":
			for n in int(step.count):
				var one := entry.duplicate()
				one.merge({"id": "%s_%d" % [step.target, n], "target": step.target, "at": [i * 100 + 100 + n * 10, 0]}, true)
				made.append(one)
		else:
			made.append(entry)
	return made
