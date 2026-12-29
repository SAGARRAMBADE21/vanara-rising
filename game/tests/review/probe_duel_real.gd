extends "res://tests/places_stage.gd"
## Review probe: the spawner with the REAL Quests, Save, Places and Cinematics. Prints what happens, judges little.

var spawner: Node3D
var movie: Node
var log_from := 0
var log: Array[String] = []
var center := Vector3(0, 10, 0)

func now() -> int:
	return Engine.get_physics_frames() - log_from

func say(what: String) -> void:
	log.append("%d:%s" % [now(), what])

func _initialize() -> void:
	await process_frame
	film_answers = false
	set_stage()
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 8
	events.cinematic_requested.disconnect(_film)
	events.cinematic_requested.connect(func(id): say("requested " + id))
	events.cinematic_started.connect(func(id): say("started " + id))
	events.cinematic_finished.connect(func(id): say("finished " + id))
	events.encounter_started.connect(func(id): say("fight " + id))
	events.encounter_cleared.connect(func(id): say("CLEARED " + id))
	events.dialogue_requested.connect(func(id): say("words " + id))
	world = Fakes.FlatWorld.new()
	root.add_child(world)
	fights = [{"id": "vali_duel", "position": [0, 10, 0]}]
	list = [{"id": "throne", "type": "interact", "at": [400, 400]}]
	DirAccess.make_dir_recursive_absolute(folder + "_films")
	for row in [["vali_arrow", 1.0], ["vow", 1.5]]:
		var f := FileAccess.open(folder + "_films/%s.json" % row[0], FileAccess.WRITE)
		f.store_string(JSON.stringify({"origin": [0, 0, 0], "ground": false, "actors": [], "cues": [], "events": [],
			"shots": [{"seconds": row[1], "from": {"at": [0, 2, 5], "look": [0, 1, 0], "fov": 50}, "to": {"at": [0, 2, 4], "look": [0, 1, 0], "fov": 50}}]}))
		f.close()

	for mode in ["none", "missing", "real"]:
		for order in ["story,yield", "yield,story", "story,3,yield", "yield,3,story"]:
			await fresh(mode)
			await act(order)
			await ticks(150)
			report("%-7s %s" % [mode, order])
	for late in [28, 29, 30, 31, 32, 60]:
		await fresh("real")
		await act("yield,%d,story" % late)
		await ticks(150)
		report("real    story %d ticks after yield" % late)
	await fresh("real")
	events.cinematic_requested.emit(&"vow")
	await ticks(5)
	await act("story,yield")
	await ticks(260)
	report("real    another cinematic (1.5 s) is playing")
	await fresh("real")
	await act("yield,story")
	await ticks(10)
	movie.skip()
	await ticks(10)
	report("real    skipped after 10 ticks")

	await fresh("real")
	await act("story,yield")
	await ticks(10)
	events.player_restored.emit(&"camp")
	await ticks(3)
	report("restore while the arrow plays", true)
	await act("story,yield")
	await ticks(150)
	report("  the second duel")
	await fresh("real")
	await act("story")
	events.player_kneeling.emit()
	await ticks(150)
	events.player_restored.emit(&"camp")
	await ticks(3)
	report("kneel right after the request", true)
	await act("story,yield")
	await ticks(150)
	report("  the second duel")

	# Loads. abort() first, as the contract says.
	for gap in [0, 1, 2]:
		await fresh("real")
		check(save.save_now(0), "save")
		await act("story,yield")
		await ticks(10)
		movie.abort()
		if gap: await ticks(gap)
		spawner.free()
		check(save.load_slot(0), "load")
		await ticks(3)
		report("abort, %d ticks, old world freed, load" % gap)
	await fresh("real")
	check(save.save_now(0), "save")
	await act("story,yield")
	await ticks(10)
	movie.abort()
	check(save.load_slot(0), "load")
	spawner.queue_free()
	await ticks(3)
	report("abort, load, old world queue_free")
	await fresh("real")
	check(save.save_now(0), "save")
	await act("story,yield")
	await ticks(10)
	movie.abort()
	check(save.load_slot(0), "load")
	await ticks(3)
	report("abort, load, old spawner KEPT, no player_restored")
	await fresh("real")
	check(save.save_now(0), "save")
	await act("yield")
	check(save.load_slot(0), "load")
	await ticks(40)
	report("load during the fallback, old spawner KEPT")
	for file in DirAccess.get_files_at(folder + "_films"):
		DirAccess.remove_absolute(folder + "_films/" + file)
	DirAccess.remove_absolute(folder + "_films")
	finish("probe_duel_real")

func fresh(mode: String) -> void:
	close_dialogue()
	if movie: movie.free()
	if is_instance_valid(spawner): spawner.free()
	movie = null
	save.new_game()
	quests.jump_to("ch3_kishkindha", "duel")
	build(center)
	if mode != "none":
		movie = load("res://cinematics/cinematics.gd").new()
		movie.folder = folder + ("_films/" if mode == "real" else "_nothing/")
		root.add_child(movie)
	spawner = load("res://actors/enemies/encounter_spawner.gd").new()
	spawner.enemy_scene = load("res://tests/fixtures/enemy_spawner/enemy.tscn")
	spawner.data_path = folder + "_films/fights.json"
	var f := FileAccess.open(spawner.data_path, FileAccess.WRITE)
	f.store_string(JSON.stringify([{"id": "vali_duel", "position": [0, 10, 0], "radius": 14, "waves": [[{"kind": "vali", "offset": [0, 0, -4]}]]}]))
	f.close()
	root.add_child(spawner)
	await ticks(4)
	close_dialogue()
	check(spawner.get_child_count() == 1, "Vali is there")
	log.clear()
	log_from = Engine.get_physics_frames()

func act(what: String) -> void:
	for part in what.split(","):
		if part == "story": events.story_event.emit(&"vali_arrow")
		elif part == "yield": spawner.get_child(-1).finish()
		else: await ticks(int(part))

func report(title: String, keep := false) -> void:
	print("%s | %s | flag=%s step=%s control=%s" % [title, "  ".join(log), save.flags.contains("encounter/vali_duel"), step_id(), player.control])
	close_dialogue()
	if keep:
		log.clear()
		log_from = Engine.get_physics_frames()
