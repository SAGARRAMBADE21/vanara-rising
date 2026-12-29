extends SceneTree
## Sets the stage for the tests of Places: the real quests, dialogue and saves in a folder of their own,
## a fake player, and fake cinematics that take a few ticks.

const Fakes := preload("res://tests/places_fakes.gd")
var folder := "user://test_places_%d" % OS.get_process_id()  # two tests may run at once

var checks := 0
var failed := 0
var events: Node
var save: Node
var quests: Node
var dialogue: Node
var player: Fakes.FakePlayer
var places: Node
var world: Node3D
var list: Array      # what places.json and encounters.json hold in this test, [] = the real files
var fights: Array
var heard: Dictionary = {}  # signal/id -> how often
var film_answers := true
var film_ticks := 5
var markers: Array = []


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failed += 1
		print("FAIL ", what)


func finish(title: String) -> void:
	if failed == 0:
		print("OK %s %d" % [title, checks])
	if DirAccess.dir_exists_absolute(folder):
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	quit(0 if failed == 0 else 1)


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func times(what: String) -> int:
	return heard.get(what, 0)


func _note(kind: String, id: Variant) -> void:
	var key := "%s/%s" % [kind, id]
	heard[key] = heard.get(key, 0) + 1


## Call once, after the first frame.
func set_stage() -> void:
	# The same ticks, only sooner.
	Engine.physics_ticks_per_second = 1200
	Engine.time_scale = 20.0
	Engine.max_physics_steps_per_frame = 40
	events = root.get_node("Events")
	save = root.get_node("Save")
	quests = root.get_node("Quests")
	dialogue = root.get_node("Dialogue")
	root.get_node("Sound").free()  # sounds still playing at the end count as leaks
	save.folder = folder
	events.zone_entered.connect(func(id: StringName) -> void: _note("zone", id))
	events.interacted.connect(func(id: StringName) -> void: _note("used", id))
	events.item_collected.connect(func(id: StringName, _n: int) -> void: _note("item", id))
	events.dialogue_requested.connect(func(id: StringName) -> void: _note("talk", id))
	events.checkpoint_reached.connect(func(id: StringName, _at: Vector3) -> void: _note("checkpoint", id))
	events.mood_requested.connect(func(id: StringName, _s: float) -> void: _note("mood", id))
	events.story_event.connect(func(id: StringName) -> void: _note("story", id))
	events.toast.connect(func(text: String) -> void: _note("toast", text))
	events.marker_changed.connect(func(at: Vector3, shown: bool) -> void: markers.append([at, shown]))
	events.cinematic_requested.connect(_film)


func _film(id: StringName) -> void:
	_note("film", id)
	if not film_answers:
		return
	events.cinematic_started.emit(id)
	await ticks(film_ticks)
	events.cinematic_finished.emit(id)
	events.story_event.emit(id)


## The old player and the old places go, new ones come: as the game does on every start and load.
func build(at: Vector3) -> void:
	if places:
		places.free()
		player.free()
	player = Fakes.FakePlayer.new()
	player.position = at
	root.add_child(player)
	places = load("res://places/places.gd").new()
	places.places = list.duplicate(true)
	places.encounters = fights.duplicate(true)
	root.add_child(places)
	places.build(world)


func close_dialogue() -> void:
	while dialogue.active():
		dialogue.advance()


func step_id() -> String:
	return quests.current().get("id", "")


func go(at: Vector3) -> void:
	player.position = at
	await ticks(3)


## Uses the thing with this id nearest to the player, if there is one within reach.
func use(id: String) -> bool:
	var best: Area3D = null
	for thing: Area3D in get_nodes_in_group("interactable"):
		if thing.interact_id == StringName(id) and thing.global_position.distance_to(player.position) < 4.0:
			if not best or thing.global_position.distance_to(player.position) < best.global_position.distance_to(player.position):
				best = thing
	if best:
		best.interact(player)
	return best != null


func save_game(slot := 1) -> void:
	check(save.save_now(slot), "the game can be saved")


func load_game(at: Vector3, slot := 1) -> void:
	check(save.load_slot(slot), "the save can be loaded")
	build(at)
	await ticks(3)
