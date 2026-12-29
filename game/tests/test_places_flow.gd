extends "res://tests/places_stage.gd"
## A robot that only teleports and uses things finishes every step in order, then once more with a
## save and a load inside every step. Real places when places.json is there, else a made-up row.

var land: Node3D
var real := FileAccess.file_exists("res://data/places.json")


func _initialize() -> void:
	await process_frame
	set_stage()
	if real:
		land = Node3D.new()
		land.set_script(load("res://tests/places_land.gd"))
	else:
		land = Fakes.FlatWorld.new()
	root.add_child(land)
	if real:
		land.build()
		put_places([], [], land)
	else:
		put_places(_row(), _fights(), land)
	await _play(false)
	_check_counts()
	var empty := {"flags": {"version": 1, "facts": []}, "quests": {"index": 0, "count": 0, "early": {}, "completed": false},
			"places": {"version": 1}, "at": Vector3(0, 500, 0)}
	await load_game(empty)
	await _play(true)
	finish("places_flow" if real else "places_flow (made-up places)")


func _play(reload: bool) -> void:
	quests.begin()
	while not quests.completed:
		var step: Dictionary = quests.current()
		var before: int = quests.index
		var how := " (reload)" if reload else ""
		await ticks(2)
		if reload:
			var units := 1 if int(step.count) > 1 else 0
			for i in units:
				await _unit(step)
			var saved := save_game()
			check(quests.index == before, "%s waits for all its parts%s" % [step.id, how])
			for i in int(step.count) - units:
				await _unit(step)
			check(quests.index == before + 1, "%s ends before the load" % step.id)
			await load_game(saved)
			check(quests.index == before and quests.count == units, "%s is back after the load" % step.id)
			for i in int(step.count) - units:
				await _unit(step)
		else:
			for i in int(step.count):
				check(quests.index == before, "%s is not over after %d of %d" % [step.id, i, step.count])
				await _unit(step)
		check(quests.index == before + 1, "%s/%s can be finished once%s" % [step.chapter, step.id, how])
		check(player.control, "%s gives control back" % step.id)
		if quests.index == before:
			return


## One use, one item, one fight, one arrival.
func _unit(step: Dictionary) -> void:
	dialogue.close_all()
	var index: int = quests.index
	var count: int = quests.count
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
		if quests.index != index or quests.count != count:
			break
		await physics_frame
		dialogue.close_all()
	await ticks(3)
	dialogue.close_all()


func _check_counts() -> void:
	for step: Dictionary in quests.steps:
		var kind: String = {"interact": "used", "collect": "item", "talk": "talk", "event": "film"}.get(step.type, "")
		if kind != "" and step.target != "flight_done":
			check(times("%s/%s" % [kind, step.target]) == int(step.count), "%s happens %d times, not %d" % [step.target, step.count, times("%s/%s" % [kind, step.target])])
	check(times("film/flight_done") == 0, "the flight asks for no cinematic")
	check(times("film/vali_arrow") == 1, "the duel ends with one cinematic")


func _fights() -> Array:
	var fights := []
	for i in quests.steps.size():
		if quests.steps[i].type == "clear":
			fights.append({"id": quests.steps[i].target, "position": [i * 100 + 100, 10, 0]})
	return fights


func _row() -> Array:
	var list := []
	for i in quests.steps.size():
		var step: Dictionary = quests.steps[i]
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
				list.append(one)
		else:
			list.append(entry)
	return list
