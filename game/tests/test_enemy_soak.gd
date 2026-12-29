extends "res://tests/fixtures/enemies/enemy_test.gd"
## Twelve enemies fight for a minute.


func run() -> void:
	fresh()
	var foes: Array = []
	for i in 12:
		var way := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0)
		var foe := enemy([&"raider", &"spear", &"brute", &"shade_wolf"][i % 4], way * 10.0, atan2(way.x, way.z))
		foe.combatant.health = 1000000.0
		foes.append(foe)
	var hero := fighter(Vector3.ZERO)
	await ticks(120)
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var most := 0
	var attacks := 0
	for i in 3600:
		await physics_frame
		var busy := 0
		for foe: Node in foes:
			busy += int(foe.brain.state in [TELEGRAPH, STRIKE, RECOVER])
			attacks += int(foe.brain.state == TELEGRAPH and foe.brain.time < 1.0 / 60.0)
		most = maxi(most, busy)
		if i % 45 == 0:
			strike(hero, foes[(i / 45) % 12], 5.0, 20.0, i % 90 == 0)
	check(most <= 2, "never more than two attack")
	check(attacks > 20, "they keep fighting, %d attacks" % attacks)
	check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) == nodes, "no growth in nodes")
	await ticks(60)
	check(Performance.get_monitor(Performance.OBJECT_COUNT) < objects + 60, "no growth in objects, %d more" % (Performance.get_monitor(Performance.OBJECT_COUNT) - objects))
	for foe: Node3D in foes:
		check(foe.position.y > -0.5 and flat(foe, hero) < 20.0, "%s is still in the fight" % foe.kind)
	finish("enemy_soak")
