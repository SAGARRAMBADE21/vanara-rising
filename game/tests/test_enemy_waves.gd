extends "res://tests/fixtures/enemies/enemy_test.gd"
## Real enemies from the real spawner: a later wave comes looking for the player.


func run() -> void:
	for kind: String in ["raider", "brute"]:
		fresh()
		var path := "user://test_enemy_waves_%d.json" % OS.get_process_id()
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify([{"id": "waves", "position": [0, 0, 0], "radius": 28, "flag": "encounter/waves", "waves": [
			[{"kind": "raider", "offset": [0, 0, -4]}],
			[{"kind": kind, "offset": [2, 0, -4]}, {"kind": kind, "offset": [-2, 0, -4]}]]}]))
		file.close()
		var hero := fighter(Vector3(0.0, 0.0, 25.0))
		var spawner: Node3D = load("res://actors/enemies/encounter_spawner.gd").new()
		spawner.data_path = path
		spawner.flags = load("res://save/world_flags.gd").new()
		world.add_child(spawner)
		DirAccess.remove_absolute(path)
		await ticks(60)
		check(spawner.get_child_count() == 1 and spawner.get_child(0).brain.state == PATROL, "the first wave waits to be found")
		spawner.get_child(0).combatant.receive({"attacker": hero.combatant, "strike": AttackDef.new(), "damage": 5000.0, "position": Vector3.ZERO})
		await ticks(150)
		var second := spawner.get_children()
		check(second.size() == 2, "the second wave is there")
		for foe: Node in second:
			check(await until(func() -> bool: return foe.senses.target == hero, 10.0), "a %s of the second wave finds the player" % kind)
	finish("enemy_waves")
