extends "res://tests/places_stage.gd"
## Places together with the real player of cinematics: films with and without a file, broken off, and waiting for another.

const LIST := [
	{"id": "vision", "type": "cinematic", "target": "vision_ashoka", "at": [4000, 40, 0], "chapter": "ch6_sampati", "steps": ["vision"], "cinematic": "vision_ashoka", "radius": 40},
	{"id": "offer", "type": "interact", "target": "sun_offering", "at": [0, 0], "chapter": "ch1_river", "steps": ["pray"], "cinematic": "vow"},
	{"id": "vow_fire", "type": "interact", "at": [0, 50], "chapter": "", "steps": ["vow"], "cinematic": "vow"},
	{"id": "proof", "type": "cinematic", "target": "rama_test", "at": [100, 0], "chapter": "ch1_river", "steps": ["proof"], "cinematic": "rama_test", "radius": 10},
	{"id": "friend", "type": "person", "at": [5, 0], "chapter": "", "steps": [], "model": "sampati"},
	{"id": "pair", "type": "talk", "at": [20, 0], "chapter": "", "steps": [], "dialogue": "ch6_sampati", "people": [{"model": "rama"}, {"model": "lakshmana"}]},
]
const AWAY := Vector3(-900, 10, 0)

var films: Node


func _initialize() -> void:
	await process_frame
	film_answers = false
	set_stage()
	world = Fakes.FlatWorld.new()
	root.add_child(world)
	_new_films()
	list = LIST
	fights = [{"id": "scouts", "position": [200, 10, 0]}]
	save.new_game()
	DirAccess.make_dir_recursive_absolute(folder)
	events.cinematic_started.connect(func(id: StringName) -> void: _note("started", id))
	events.cinematic_finished.connect(func(id: StringName) -> void: _note("finished", id))

	await _vision("with a file that names its event", "vision_ashoka")
	DirAccess.remove_absolute(folder + "/vision_ashoka.json")
	await _vision("without a file")

	await _start("ch1_river", "pray")
	await go(Vector3(0, 10, 0))
	check(use("sun_offering"), "something to use")
	await _until(func() -> bool: return step_id() != "pray")
	await ticks(100)
	check(times("finished/vow") == 1 and times("used/sun_offering") == 1, "a used thing counts once without a file")
	check(times("story/vow") == 0, "and tells no event")

	_write("vow", "")
	_write("vision_ashoka", "vision_ashoka")
	_write("rama_test", "rama_test")
	_write("opening", "")
	await _load_during_vow()
	await _fall_during_vow()
	await _gone_during_vow()
	await _broken_off("ch6_sampati", "vision", "vision_ashoka", func() -> void: films.abort())
	await _broken_off("ch6_sampati", "vision", "vision_ashoka", func() -> void: events.player_restored.emit(&"start"))
	await _broken_off("ch1_river", "proof", "rama_test", func() -> void: films.abort())
	await _broken_off("ch1_river", "proof", "rama_test", func() -> void: events.player_restored.emit(&"start"))
	_new_films()  # now Places hears of a fall first
	await _fall_during_vow()
	await _broken_off("ch6_sampati", "vision", "vision_ashoka", func() -> void: events.player_restored.emit(&"start"))
	await _broken_off("ch6_sampati", "vision", "vision_ashoka", func() -> void:
		events.player_kneeling.emit()
		films.abort())
	await _waiting(false, films.skip)
	await _waiting(true, films.skip)
	await _waiting(false, films.abort)
	_test_files()
	finish("places_films")


func _new_films() -> void:
	if films:
		films.free()
	films = load("res://cinematics/cinematics.gd").new()
	films.folder = folder + "/"
	root.add_child(films)


## Much longer than any test: only a skip or an abort ends it.
func _write(id: String, event: String, seconds := 1000.0) -> void:
	var file := FileAccess.open(folder + "/%s.json" % id, FileAccess.WRITE)
	file.store_string(JSON.stringify({"ground": false, "origin": [0, 10, 0], "event": event,
			"shots": [{"seconds": seconds, "from": {"at": [0, 2, 5], "look": [0, 1, 0]}}]}))
	file.close()


func _start(chapter: String, step: String) -> void:
	films.abort()
	save.new_game()
	build(AWAY)
	close_dialogue()
	quests.jump_to(chapter, step)
	close_dialogue()
	await ticks(3)
	heard.clear()


func _film_runs(id: StringName) -> bool:
	await _until(func() -> bool:
		close_dialogue()
		return films.playing() == id)
	return films.playing() == id


func _use_fire(what: String) -> void:
	await go(Vector3(0, 10, 50))
	check(use("vow_fire"), "the fire can be used " + what)
	check(await _film_runs(&"vow"), "the vow plays " + what)
	await ticks(3)


func _vow_ends_once(what: String) -> void:
	await _use_fire(what)
	films.skip()
	await ticks(3)
	close_dialogue()
	await ticks(100)
	check(times("used/vow_fire") == 1 and step_id() == "enter", "the vow counts once " + what)


func _load_during_vow() -> void:
	await _start("ch1_river", "vow")
	save_game(0)
	await _use_fire("before a load")
	films.abort()
	await load_game(AWAY, 0)
	await ticks(100)
	check(step_id() == "vow" and times("used/vow_fire") == 0, "a load during the vow goes back to it")
	await _vow_ends_once("after a load")


func _fall_during_vow() -> void:
	await _start("ch1_river", "vow")
	save_game(0)
	var saved := FileAccess.get_file_as_string(folder + "/slot_0.json")
	await _use_fire("before a fall")
	events.player_restored.emit(&"start")
	await ticks(100)
	check(films.playing() == &"" and step_id() == "vow" and times("used/vow_fire") == 0, "a vow broken off by a fall does not count")
	check(saved != "" and FileAccess.get_file_as_string(folder + "/slot_0.json") == saved, "and saves nothing")
	await _vow_ends_once("after a fall")


func _gone_during_vow() -> void:
	await _start("ch1_river", "vow")
	await _use_fire("before the films go")
	films.free()
	await ticks(100)
	check(step_id() == "vow" and times("used/vow_fire") == 0, "a vow does not count when its player is taken away")
	_new_films()
	await _vow_ends_once("with new films")


func _broken_off(chapter: String, step: String, id: StringName, how: Callable) -> void:
	await _start(chapter, step)
	await go(Vector3(100, 10, 0))
	for i in 2:
		check(await _film_runs(id), "%s plays, time %d" % [id, i + 1])
		await ticks(3)
		how.call()
		await ticks(3)
		check(step_id() == step and times("story/" + id) == 0, "%s broken off tells nothing" % id)
	check(await _film_runs(id), "%s plays again" % id)
	films.skip()
	await ticks(100)
	check(step_id() != step and times("story/" + id) == 1, "%s ends its step once" % id)


## A film of the step behind a long one, which began before or after Places was built.
func _waiting(before: bool, end: Callable) -> void:
	await _start("ch6_sampati", "sampati")
	events.cinematic_requested.emit(&"opening")
	await _film_runs(&"opening")
	if before:
		build(AWAY)
	quests.jump_to("ch6_sampati", "vision")
	close_dialogue()
	heard.clear()
	await ticks(300)
	close_dialogue()
	await ticks(300)
	check(films.playing() == &"opening" and times("film/vision_ashoka") == 1, "the vision waits for the opening")
	check(step_id() == "vision" and times("story/vision_ashoka") == 0, "and is not passed over")
	end.call()
	check(await _film_runs(&"vision_ashoka"), "then the vision plays")
	films.skip()
	await ticks(100)
	check(step_id() == "wings" and times("story/vision_ashoka") == 1, "and ends its step once")


## A film that was shown without telling the event of its step counts as broken off, so its file must name it.
func _test_files() -> void:
	var of_step := {}
	for chapter: Dictionary in _read("quests").chapters:
		for step: Dictionary in chapter.steps:
			if step.type == "event":
				of_step[step.target] = true
	for entry: Dictionary in _read("places"):
		var path := "res://data/cinematics/%s.json" % entry.get("cinematic", "")
		var target: String = entry.get("target", entry.id)
		if entry.type == "cinematic" and of_step.has(target) and FileAccess.file_exists(path):
			check(JSON.parse_string(FileAccess.get_file_as_string(path)).get("event", "") == target, path + " names the event " + target)


func _read(id: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % id))


func _vision(what: String, event := "") -> void:
	if event != "":
		_write("vision_ashoka", event, 0.3)
	await _start("ch6_sampati", "vision")
	await _until(func() -> bool:
		close_dialogue()
		return films.playing() != &"" or step_id() != "vision")
	if event != "":
		var people := _people()
		check(people.size() == 3 and people.all(func(one: Node3D) -> bool: return not one.visible), "nobody stands there twice " + what)
	await _until(func() -> bool: return step_id() != "vision")
	await ticks(100)
	check(step_id() == "wings", "the step ends " + what)
	check(times("started/vision_ashoka") == 1 and times("finished/vision_ashoka") == 1, "one film " + what)
	check(times("story/vision_ashoka") == 1, "one event " + what)
	check(_people().all(func(one: Node3D) -> bool: return one.visible), "everybody is back " + what)


func _people() -> Array:
	return places.find_children("*", "CharacterModel", true, false)


func _until(done: Callable) -> void:
	for i in 3000:
		if done.call():
			return
		await physics_frame
