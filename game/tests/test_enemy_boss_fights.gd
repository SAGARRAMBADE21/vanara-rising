extends "res://tests/fixtures/enemies/boss_test.gd"
## The bosses from the real spawner, in the real encounters: the player kneels, comes back and wins.

const STEPS := {"watcher": ["ch5_cave", "watcher"], "vali_duel": ["ch3_kishkindha", "duel"], "vikataksha": ["ch7_leap", "general"]}

var spawner: Node3D
var started: Array[StringName] = []
var cleared: Array[StringName] = []
var story: Array[StringName] = []
var shards := 0


func run() -> void:
	listen()
	root.get_node("Save").folder = "user://test_enemy_boss_fights_%d" % OS.get_process_id()
	events.encounter_started.connect(func(id: StringName) -> void: started.append(id))
	events.encounter_cleared.connect(func(id: StringName) -> void: cleared.append(id))
	events.story_event.connect(func(id: StringName) -> void: story.append(id))
	events.item_collected.connect(func(id: StringName, amount: int) -> void: shards += amount if id == &"ember_shard" else 0)
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/encounters.json")):
		if STEPS.has(row.id):
			await _fight(row)
	await _long_fight()
	finish("enemy_boss_fights")


func _foes() -> Array:
	return spawner.get_children().filter(func(node: Node) -> bool: return node.has_signal(&"out_of_fight"))


func _boss() -> Node:
	return _foes()[0] if _foes() else null


func _fight(row: Dictionary) -> void:
	var id := StringName(row.id)
	var middle := Vector3(row.position[0], row.position[1], row.position[2])
	fresh(0.0)
	block(middle + Vector3.DOWN * 0.5, Vector3(120.0, 1.0, 120.0))
	started.clear()
	cleared.clear()
	story.clear()
	bar.clear()
	shards = 0
	root.get_node("Quests").jump_to(STEPS[row.id][0], STEPS[row.id][1])
	spawner = load("res://actors/enemies/encounter_spawner.gd").new()
	spawner.flags = load("res://save/world_flags.gd").new()
	world.add_child(spawner)
	var hero := fighter(middle + Vector3(0.0, 0.0, 10.0))
	check(await until(func() -> bool: return started == ([id] as Array[StringName]), 2.0), "%s starts" % id)
	var foe := _boss()
	check(await until(func() -> bool: return said(&"shown") == 1, 5.0), "%s sees the player and shows its bar" % id)
	# Into the second phase, then the player kneels.
	weaken(foe, 0.3)
	strike(hero, foe, 1.0)
	if id != &"watcher":
		check(await until(func() -> bool: return said(&"phase") == 1, 12.0), "%s changes" % id)
	await ticks(120)
	events.player_kneeling.emit()
	await ticks(5)
	check(_foes().is_empty() and said(&"hidden") == 1, "%s leaves with its bar when the player kneels" % id)
	check(world.get_child_count() == 3 and spawner.get_child_count() == 0, "%s leaves nothing behind" % id)
	events.player_restored.emit(&"camp")
	bar.clear()
	await until(func() -> bool: return _boss() != null, 2.0)
	foe = _boss()
	check(_foes().size() == 1 and foe.combatant.health == foe.combatant.max_health and foe.brain.phase == 1, "%s is fresh again" % id)
	check(foe.data == foe.kinds()[String(foe.kind)] and not foe.data.attacks.is_empty(), "%s has its first attacks" % id)
	await until(func() -> bool: return said(&"shown") == 1, 5.0)
	await ticks(180)
	# The end.
	for i in 60 * 20:
		if not is_instance_valid(foe) or foe.brain.state in [DEFEATED, YIELDED]:
			break
		strike(hero, foe, 60.0)
		await ticks(3)
	check(said(&"hidden") == 1, "%s takes its bar with it" % id)
	if id == &"vali_duel":
		check(story == ([&"vali_arrow"] as Array[StringName]) and cleared.is_empty(), "the duel waits for the arrow")
		events.cinematic_started.emit(&"vali_arrow")
		await ticks(120)
		check(cleared.is_empty() and foe.brain.state == YIELDED, "however long it takes")
		events.cinematic_finished.emit(&"vali_arrow")
		await ticks(300)
		var talk := root.get_node("Dialogue")
		check(talk.active() and is_instance_valid(foe), "he stays for his last words")
		while talk.active():
			talk.advance()
	await ticks(400)
	check(cleared == ([id] as Array[StringName]), "%s is over once: %s" % [id, cleared])
	check(shards == int(id != &"vali_duel"), "%s and its shards: %d" % [id, shards])
	check(_foes().is_empty() and spawner.get_child_count() == 0 and started.size() == 2, "%s doesn't come back" % id)


## Each boss fights for a minute in both phases, and leaves no nodes behind.
func _long_fight() -> void:
	for kind: StringName in [&"watcher", &"vali", &"vikataksha"]:
		fresh()
		var foe := enemy(kind, Vector3.ZERO)
		var hero := fighter(Vector3(0.0, 0.0, -8.0))
		var used := {}
		foe.brain.changed.connect(func(_from: int, to: int) -> void:
			if to == TELEGRAPH:
				used[foe.brain._attack.id] = true)
		await ticks(120)
		for node in world.get_children():
			if node.get("kind") == &"raider":
				strike(hero, node, 5000.0)
		await ticks(150)
		var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		for i in 60 * 60:
			if i % 240 == 0:  # The player moves about.
				hero.position = Vector3(0.0, 0.0, -9.0).rotated(Vector3.UP, i)
			if i == 60 * 20:
				weaken(foe, 0.4)
			for node in world.get_children():
				if node.get("kind") == &"raider" and node.brain.state != DEFEATED:
					strike(hero, node, 5000.0)
			await physics_frame
		var wanted: Array = foe.kinds()[String(kind)].attacks + foe.kinds()[String(kind)].get("second", {}).get("attacks", [])
		for row: Dictionary in wanted:
			check(used.has(row.id), "%s uses %s" % [kind, row.id])
		check(foe.position.y > -0.5 and hero.combatant.health < hero.combatant.max_health, "%s keeps fighting" % kind)
		foe.set_physics_process(false)
		await ticks(200)
		check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) <= nodes, "%s: no growth in nodes" % kind)
