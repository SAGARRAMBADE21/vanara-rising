extends SceneTree

const TYPES := {"reach": "zone", "event": "cinematic", "talk": "talk", "collect": "collect", "interact": "interact"}
const KINDS := ["raider", "spear", "brute", "shade_wolf", "watcher", "vali", "vikataksha"]

var checks := 0
var failed := false


func _initialize() -> void:
	await process_frame
	var chapters: Array = _read("quests").chapters
	var places: Dictionary = _index(_read("places"))
	var fights: Dictionary = _index(_read("encounters"))
	var steps := {"": []}
	var previous := ""
	for chapter: Dictionary in chapters:
		steps[chapter.id] = []
		for step: Dictionary in chapter.steps:
			steps[chapter.id].append(step.id)
			steps[""].append(step.id)
			_target(chapter.id, step, places, fights)
		var start: Dictionary = chapter.steps[0]
		var checkpoint: Dictionary = {}
		for p: Dictionary in places.values():
			if p.chapter == chapter.id and p.type == "checkpoint" and p.has("mood") and p.steps.is_empty():
				_check(checkpoint.is_empty(), "multiple starts " + chapter.id)
				checkpoint = p
		_check(checkpoint.get("mood") == start.mood, "start mood " + chapter.id)
		if chapter.id in ["ch4_muster", "ch5_cave", "ch6_sampati", "ch7_leap"]:
			var linked := false
			for p: Dictionary in places.values():
				if p.type == "travel" and p.get("after") == previous and p.chapter == chapter.id:
					linked = linked or (p.to == checkpoint.at and p.mood == start.mood and start.id in p.steps)
			_check(linked, "missing travel to " + chapter.id)
		previous = chapter.id
	for p: Dictionary in places.values():
		_check(steps.has(p.chapter), "unknown chapter " + p.id)
		for step: String in p.steps:
			_check(step in steps.get(p.chapter, []), "unknown step " + p.id + " " + step)
		if p.type == "gate":
			_check(p.opens.get("step") in steps[p.chapter] or p.opens.has("flag"), "gate " + p.id)
		if p.type in ["interact", "travel"]:
			_check(not p.prompt.is_empty(), "prompt " + p.id)
		if p.type == "travel":
			var arrival := false
			for cp: Dictionary in places.values():
				if cp.type == "checkpoint" and cp.at == p.to and cp.chapter in ["", p.chapter]:
					arrival = cp.steps.is_empty() or p.steps.all(func(step: String) -> bool: return step in cp.steps)
			_check(arrival, "no checkpoint on arrival from " + p.id)
			for fight: Dictionary in fights.values():
				_check(_distance(p.to, fight.position) > fight.radius, p.id + " lands in " + fight.id)
		if p.type == "talk":
			var dialogue: Dictionary = _read("dialogue/" + p.chapter)
			_check(dialogue.has(p.dialogue) and not p.people.is_empty(), "talk " + p.id)
	_pickups(places)
	_encounters(fights)
	if not failed:
		print("OK places_data ", checks)
	quit(int(failed))


func _read(id: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/" + id + ".json"))


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ", message)
		failed = true


func _index(entries: Array) -> Dictionary:
	var result := {}
	for entry: Dictionary in entries:
		_check(not entry.id.is_empty() and not result.has(entry.id), "duplicate or empty id " + entry.id)
		result[entry.id] = entry
	return result


func _distance(at: Array, center: Array) -> float:
	# Surface heights come from the terrain. A cave spot occupies a different world.
	if (at.size() == 3) != (center[1] < -150):
		return INF
	return Vector2(at[0], at[-1]).distance_to(Vector2(center[0], center[-1]))


func _target(chapter: String, step: Dictionary, places: Dictionary, fights: Dictionary) -> void:
	if step.type == "clear":
		_check(fights.has(step.target) and step.marker == step.target and not places.has(step.marker),
				"encounter marker " + step.id)
		var fight: Dictionary = fights[step.target]
		var nearby := false
		for p: Dictionary in places.values():
			if p.type == "checkpoint" and p.chapter == chapter and (p.steps.is_empty() or step.id in p.steps):
				var distance := _distance(p.at, fight.position)
				if distance > fight.radius and distance <= fight.radius + 20:
					nearby = true
		_check(nearby, "no checkpoint within 20 m outside " + step.target)
		return
	if step.target == "flight_done":
		_check(step.marker.is_empty() and not places.has(step.target), "Flight supplies flight_done")
		return
	var count := 0
	for p: Dictionary in places.values():
		if p.get("target", p.id) != step.target or p.type != TYPES[step.type]:
			continue
		if p.chapter not in ["", chapter] or (not p.steps.is_empty() and step.id not in p.steps):
			continue
		_check(step.marker.is_empty() or p.id == step.marker or step.marker in p.get("marker", []),
				"missing marker for " + p.id)
		if p.type in ["talk", "collect", "cinematic"]:
			var field: String = {"talk": "dialogue", "collect": "item", "cinematic": "cinematic"}[p.type]
			_check(p[field] == step.target, "wrong event for " + p.id)
		count += p.spots.size() if p.type == "collect" else 1
	_check(count == step.count, "wrong number of targets for " + chapter + "/" + step.id)


func _pickups(places: Dictionary) -> void:
	_check(places.lotus.spots.size() + places.mango.spots.size() == 25, "healing items")
	var stone: Dictionary = places.hidden_stone
	_check(stone.spots.size() == 7 and stone.texts.size() == 7, "stone count")
	var codex := ""
	for entry: Dictionary in _read("codex"):
		codex += entry.text + "\n"
	for line: String in stone.texts:
		_check(not line.is_empty() and line in codex, "unknown inscription " + line)
	var seen := []
	for p: Dictionary in places.values():
		if p.type == "collect":
			for spot: Array in p.spots:
				_check(spot not in seen, "duplicate pickup %s" % [spot])
				seen.append(spot)


func _encounters(fights: Dictionary) -> void:
	_check(fights.size() == 11, "eight quest fights and three patrols")
	_check(fights.shore_host.waves.size() == 3, "shore waves")
	var expected := {
		"scouts": [["raider"], ["raider", "raider"]],
		"raiders_forest": [["raider", "raider", "spear"]],
		"vali_duel": [["vali"]], "wolves_snow": [["shade_wolf", "shade_wolf", "shade_wolf"]],
		"brute_grove": [["brute", "raider", "raider"]], "watcher": [["watcher"]],
		"vikataksha": [["vikataksha"]]
	}
	for fight: Dictionary in fights.values():
		_check(fight.flag == "encounter/" + fight.id and fight.radius > 0 and not fight.waves.is_empty(),
				"bad encounter " + fight.id)
		var waves := []
		for wave: Array in fight.waves:
			_check(wave.size() in range(1, 9), "wave size " + fight.id)
			var kinds := []
			var offsets := []
			for enemy: Dictionary in wave:
				_check(enemy.kind in KINDS and enemy.offset.size() == 3 and enemy.offset not in offsets,
						"bad spawn " + fight.id)
				kinds.append(enemy.kind)
				offsets.append(enemy.offset)
			waves.append(kinds)
		if expected.has(fight.id):
			_check(waves == expected[fight.id], "wrong enemies " + fight.id)
