extends "res://tests/places_stage.gd"
## Real enemies, real quests and save, real encounters.json and land: every quest fight except the kinds without data yet.
var spawner: Node3D
var log: Array[String] = []

func _initialize() -> void:
	await process_frame
	set_stage()
	Engine.physics_ticks_per_second = 60
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 8
	events.encounter_started.connect(func(id): _note("start", id))
	events.encounter_cleared.connect(func(id): _note("cleared", id))
	world = Node3D.new()
	world.set_script(load("res://tests/places_land.gd"))
	root.add_child(world)
	world.build()
	save.new_game()
	build(Vector3(0, 500, 0))
	spawner = load("res://actors/enemies/encounter_spawner.gd").new()
	root.add_child(spawner)
	var striker: Node = load("res://combat/combatant.gd").new()
	striker.team = &"vanara"
	player.add_child(striker)
	var kinds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json"))
	var data: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/encounters.json"))
	for chapter: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json")).chapters:
		for i in chapter.steps.size():
			var step: Dictionary = chapter.steps[i]
			if step.type != "clear": continue
			var row: Dictionary = data.filter(func(r): return r.id == step.target)[0]
			var unknown := false
			for wave: Array in row.waves:
				for foe: Dictionary in wave: unknown = unknown or not kinds.has(foe.kind)
			if unknown:
				print("skipped, no data yet: ", step.target)
				continue
			var at: Vector3 = places.marker_position(StringName(step.marker))
			quests.jump_to(chapter.id, chapter.steps[0].id)
			player.position = at
			await ticks(5)
			check(times("start/" + step.target) == 0, step.target + " waits for its step")
			quests.jump_to(chapter.id, step.id)
			await ticks(3)
			check(times("start/" + step.target) == 1, step.target + " starts")
			events.player_kneeling.emit()
			await ticks(20)
			check(spawner.get_child_count() == 0, "kneeling removes them")
			events.player_restored.emit(&"camp")
			await ticks(3)
			check(times("start/" + step.target) == 2, step.target + " starts again")
			var shards := times("item/ember_shard")
			var count := 0
			for t in 900:
				if times("cleared/" + step.target): break
				if t % 40 == 30:
					for foe in spawner.get_children():
						if foe.has_signal(&"out_of_fight") and foe.collision_layer != 0:
							check(absf(foe.position.y - at.y) < 8.0, "%s %s stands near the ground: %.1f / %.1f" % [step.target, foe.kind, foe.position.y, at.y])
							foe.combatant.receive({"attacker": striker, "strike": load("res://combat/attack_def.gd").new(), "damage": 5000.0, "position": foe.position})
							count += 1
							break
				await physics_frame
				close_dialogue()
			var total := 0
			for wave: Array in row.waves: total += wave.size()
			print("%s: %d of %d beaten, shards %d, cleared %d, step now %s" % [step.target, count, total, times("item/ember_shard") - shards, times("cleared/" + step.target), step_id()])
			check(times("cleared/" + step.target) == 1 and count == total and step_id() != step.id, step.target + " ends its step")
	finish("probe_real_foes")
