extends "res://tests/fixtures/enemies/boss_test.gd"


func run() -> void:
	listen()
	await _eyes()
	await _back()
	await _end()
	finish("enemy_watcher")


## The eyes tell the attack from its first tick to the blow.
func _eyes() -> void:
	for row: Array in [["watcher_sweep", false], ["watcher_slam", true]]:
		fresh()
		var foe := enemy(&"watcher", Vector3.ZERO)
		only(foe, [row[0]])
		fighter(Vector3(0.0, 0.0, -7.0))
		var calm: float = foe.brain.eyes[0].scale.y
		await reaches(foe, TELEGRAPH, 15.0)
		for eye: Node3D in foe.brain.eyes:
			check(eye.scale.y > calm * 1.5 if row[1] else eye.scale.y < calm * 0.5, "%s shows in the eyes" % row[0])
			check(eye.global_position.y > 3.0 and (eye.global_position - foe.global_position).dot(foe.forward()) > 0.5, "the eyes are in its face")
		await reaches(foe, RECOVER, 3.0)
		check(foe.brain.eyes[0].scale.y == calm, "calm again after %s" % row[0])


func _back() -> void:
	fresh()
	var foe := enemy(&"watcher", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -3.0))
	await ticks(2)
	foe.set_physics_process(false)
	foe.rotation.y = 0.0
	var lost := {}
	for place: Array in [["front", Vector3(0.0, 0.0, -3.0)], ["side", Vector3(3.0, 0.0, 0.0)], ["back", Vector3(0.0, 0.0, 3.0)]]:
		hero.position = place[1]
		var before: float = foe.combatant.health
		strike(hero, foe, 20.0)
		lost[place[0]] = before - foe.combatant.health
	check(lost.front < 20.0 and lost.side == lost.front, "armour in front and at the side")
	check(lost.back > lost.front * 2.0, "weak from behind: %s" % lost)


func _end() -> void:
	fresh()
	bar.clear()
	var foe := enemy(&"watcher", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -8.0))
	await reaches(foe, APPROACH, 2.0)
	await ticks(2)
	check(bar == ([[&"shown", &"watcher", "The Watcher"]] as Array[Array]), "its bar appears once")
	var out := [0]
	foe.out_of_fight.connect(func(_who: Node) -> void: out[0] += 1)
	strike(hero, foe, 5000.0)
	check(foe.brain.state == DEFEATED and out[0] == 1, "it can be defeated")
	check(said(&"hidden") == 1 and foe.brain.eyes[0].scale.y < 0.1, "its bar goes and its eyes close")
	await ticks(130)
	check(not is_instance_valid(foe) and said(&"hidden") == 1, "gone, and the bar was hidden once")
