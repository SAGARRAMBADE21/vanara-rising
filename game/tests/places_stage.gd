extends SceneTree
## Sets the stage for the tests of Places: fakes, player, cinematics that take a few ticks.

const Fakes := preload("res://tests/places_fakes.gd")

var checks := 0
var failed := 0
var events: Node
var save: Fakes.FakeSave
var quests: Fakes.FakeQuests
var dialogue: Fakes.FakeDialogue
var player: Fakes.FakePlayer
var places: Node
var world: Node3D
var heard: Dictionary = {}  # signal/id -> how often
var film_answers := true
var markers: Array = []


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failed += 1
		print("FAIL ", what)


func finish(title: String) -> void:
	if failed == 0:
		print("OK %s %d" % [title, checks])
	quit(0 if failed == 0 else 1)


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func times(what: String) -> int:
	return heard.get(what, 0)


func _note(kind: String, id: Variant) -> void:
	var key := "%s/%s" % [kind, id]
	heard[key] = heard.get(key, 0) + 1


## Call once, after the first frame. The placeholders of the autoloads make way for the fakes.
func set_stage() -> void:
	# The same ticks, only sooner.
	Engine.physics_ticks_per_second = 1200
	Engine.time_scale = 20.0
	Engine.max_physics_steps_per_frame = 40
	events = root.get_node("Events")
	root.get_node("Sound").free()  # sounds still playing at the end count as leaks
	save = _swap("Save", Fakes.FakeSave.new())
	quests = _swap("Quests", Fakes.FakeQuests.new())
	dialogue = _swap("Dialogue", Fakes.FakeDialogue.new())
	dialogue.events = events
	quests.setup(events, save)
	events.dialogue_requested.connect(dialogue.play)
	events.zone_entered.connect(func(id: StringName) -> void: _note("zone", id))
	events.interacted.connect(func(id: StringName) -> void: _note("used", id))
	events.item_collected.connect(func(id: StringName, _n: int) -> void: _note("item", id))
	events.dialogue_requested.connect(func(id: StringName) -> void: _note("talk", id))
	events.checkpoint_reached.connect(func(id: StringName, _at: Vector3) -> void: _note("checkpoint", id))
	events.mood_requested.connect(func(id: StringName, _s: float) -> void: _note("mood", id))
	events.toast.connect(func(text: String) -> void: _note("toast", text))
	events.marker_changed.connect(func(at: Vector3, shown: bool) -> void: markers.append([at, shown]))
	events.cinematic_requested.connect(_film)
	player = Fakes.FakePlayer.new()
	root.add_child(player)


func _swap(autoload: String, fake: Node) -> Node:
	var old := root.get_node(autoload)
	root.remove_child(old)
	old.free()
	fake.name = autoload
	root.add_child(fake)
	return fake


func _film(id: StringName) -> void:
	_note("film", id)
	if not film_answers:
		return
	events.cinematic_started.emit(id)
	await ticks(5)
	events.cinematic_finished.emit(id)
	events.story_event.emit(id)


func put_places(list: Array, fights: Array, land: Node3D) -> void:
	world = land
	places = load("res://places/places.gd").new()
	places.places = list
	places.encounters = fights
	root.add_child(places)
	places.build(world)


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


func save_game() -> Dictionary:
	return {"flags": save.flags.snapshot(), "quests": quests.snapshot(), "places": places.snapshot(), "at": player.position}


## In the order the brief gives: facts, quests, player, triggers. The open dialogue is gone.
func load_game(value: Dictionary) -> void:
	dialogue.open.clear()
	save.flags.restore(value.flags)
	quests.restore(value.quests)
	player.position = value.at
	places.restore(value.places)
	await ticks(3)
