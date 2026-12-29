extends "res://tests/places_stage.gd"
## Places together with the real player of cinematics: a film with a file, and one without.

const LIST := [
	{"id": "vision", "type": "cinematic", "target": "vision_ashoka", "at": [4000, 40, 0], "chapter": "ch6_sampati", "steps": ["vision"], "cinematic": "vision_ashoka", "radius": 40},
	{"id": "offer", "type": "interact", "target": "sun_offering", "at": [0, 0], "chapter": "ch1_river", "steps": ["pray"], "cinematic": "vow"},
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
	films = load("res://cinematics/cinematics.gd").new()
	films.folder = folder + "/"
	root.add_child(films)
	list = LIST
	fights = [{"id": "scouts", "position": [200, 10, 0]}]
	save.new_game()
	DirAccess.make_dir_recursive_absolute(folder)
	events.cinematic_started.connect(func(id: StringName) -> void: _note("started", id))
	events.cinematic_finished.connect(func(id: StringName) -> void: _note("finished", id))

	await _vision("with a file that names its event", "vision_ashoka")
	await _vision("with a file that names no event", "")
	DirAccess.remove_absolute(folder + "/vision_ashoka.json")
	await _vision("without a file")

	save.new_game()
	build(AWAY)
	close_dialogue()
	await go(Vector3(0, 10, 0))
	heard.clear()
	check(use("sun_offering"), "something to use")
	await _until(func() -> bool: return step_id() != "pray")
	await ticks(100)
	check(times("finished/vow") == 1 and times("used/sun_offering") == 1, "a used thing counts once without a file")
	check(times("story/vow") == 0, "and tells no event")
	finish("places_films")


func _vision(what: String, event: Variant = null) -> void:
	if event != null:
		var file := FileAccess.open(folder + "/vision_ashoka.json", FileAccess.WRITE)
		file.store_string(JSON.stringify({"ground": false, "origin": [0, 10, 0], "event": event,
				"shots": [{"seconds": 0.3, "from": {"at": [0, 2, 5], "look": [0, 1, 0]}}]}))
		file.close()
	save.new_game()
	build(AWAY)
	close_dialogue()
	quests.jump_to("ch6_sampati", "vision")
	heard.clear()
	close_dialogue()
	await _until(func() -> bool:
		close_dialogue()
		return films.playing() != &"" or step_id() != "vision")
	if event != null:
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
