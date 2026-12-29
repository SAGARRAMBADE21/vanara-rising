extends "res://tests/fixtures/enemies/enemy_test.gd"


func run() -> void:
	await _attack_cycle()
	await _sight()
	await _cover()
	await _memory()
	await _wakes()
	await _leash()
	await _stagger()
	await _target_falls()
	finish("enemy_states")


func _attack_cycle() -> void:
	fresh()
	var foe := enemy(&"raider", Vector3.ZERO)
	var path: Array[int] = []
	var signs: Array[Array] = []
	var count := [0, 0]
	foe.brain.changed.connect(func(_from: int, to: int) -> void: path.append(to))
	var on_sign := func(actor: Node3D, seconds: float, heavy: bool) -> void: signs.append([actor, seconds, heavy])
	events.telegraph.connect(on_sign)
	await ticks(30)
	check(foe.brain.state == PATROL, "it patrols when nobody is there")
	var hero := fighter(Vector3(0.0, 0.0, -12.0))
	check(await reaches(foe, TELEGRAPH, 15.0), "it attacks in the end")
	while foe.brain.state == TELEGRAPH:
		count[0] += 1
		await physics_frame
	check(foe.brain.state == STRIKE, "the strike follows the telegraph")
	check(await reaches(foe, RECOVER, 1.0), "it recovers")
	while foe.brain.state == RECOVER:
		count[1] += 1
		await physics_frame
	check(foe.brain.state == CIRCLE, "it circles again after recovering")
	var order: Array[int] = [APPROACH, CIRCLE, APPROACH, TELEGRAPH, STRIKE, RECOVER, CIRCLE]
	check(path.slice(0, 7) == order, "order of states %s" % [path])
	check(signs.size() == 1 and signs[0][0] == foe, "one sign for one attack")
	var def: Dictionary = foe.data.attacks[1 if signs[0][2] else 0]
	check(absf(signs[0][1] * 60.0 - def.windup) < 0.01, "the sign tells how long the windup lasts")
	check(absi(count[0] - int(def.windup)) <= 1, "windup %d ticks, wanted %d" % [count[0], def.windup])
	check(absi(count[1] - int(def.recovery)) <= 1, "recovery %d ticks, wanted %d" % [count[1], def.recovery])
	check(hero.combatant.health < hero.combatant.max_health, "the blow lands")
	events.telegraph.disconnect(on_sign)


func _sight() -> void:
	fresh()
	var foe := enemy(&"raider", Vector3.ZERO)
	fighter(Vector3(0.0, 0.0, 9.0))
	await ticks(20)
	check(foe.brain.state == PATROL and not foe.senses.has_lead(), "it doesn't see behind its back")
	fresh()
	foe = enemy(&"raider", Vector3.ZERO)
	block(Vector3(0.0, 2.0, -5.0), Vector3(8.0, 4.0, 0.5))
	fighter(Vector3(0.0, 0.0, -9.0))
	await ticks(20)
	check(foe.brain.state == PATROL, "it doesn't see through a wall")
	fresh()
	foe = enemy(&"raider", Vector3.ZERO)
	fighter(Vector3(0.0, 0.0, -30.0))
	await ticks(20)
	check(foe.brain.state == PATROL, "it doesn't see further than its sight")
	fresh()
	foe = enemy(&"raider", Vector3.ZERO)
	fighter(Vector3(0.0, 0.0, -9.0))
	await ticks(20)
	check(foe.brain.state == APPROACH, "it sees what stands in front of it")


## The target slips behind a wall: before the attack, and in the middle of it.
func _cover() -> void:
	for kind: StringName in [&"raider", &"spear", &"brute", &"shade_wolf"]:
		var far := kind == &"spear"
		fresh()
		block(Vector3(-4.92, 2.0, -1.9 if far else -1.1), Vector3(10.0, 4.0, 0.2))
		var foe := enemy(kind, Vector3.ZERO)
		var hero := fighter(Vector3(0.36, 0.0, -3.8 if far else -2.2))
		var blind := [0]
		foe.brain.changed.connect(func(_from: int, to: int) -> void: blind[0] += int(to == TELEGRAPH and not foe.clear_to(hero)))
		await reaches(foe, APPROACH, 2.0)
		for i in 10:
			hero.position.x -= 0.12
			await physics_frame
		var health: float = hero.combatant.health
		for i in 240:
			await physics_frame
			if foe.clear_to(hero):  # It found its way round the wall.
				break
		check(blind[0] == 0, "%s doesn't start an attack without seeing the target" % kind)
		check(hero.combatant.health == health, "%s doesn't strike through a wall" % kind)

		fresh()
		foe = enemy(kind, Vector3.ZERO)
		hero = fighter(Vector3(0.0, 0.0, -4.0))
		await reaches(foe, TELEGRAPH, 15.0)
		await ticks(3)
		health = hero.combatant.health
		var middle: Vector3 = (foe.position + hero.position) * 0.5 + Vector3.UP * 2.0
		var wall := block(middle, Vector3(8.0, 4.0, 0.1))
		wall.look_at(Vector3(hero.position.x, 2.0, hero.position.z))
		await ticks(2)
		var seen_at: Vector3 = hero.position
		hero.position += wall.global_basis.x * 1.5
		await reaches(foe, STRIKE, 2.0)
		check(foe.senses.lead().distance_to(seen_at) < 0.1, "%s doesn't follow the target behind a wall" % kind)
		hero.position = seen_at
		await reaches(foe, RECOVER, 1.0)
		check(hero.combatant.health == health, "%s doesn't land a blow through a new wall" % kind)


func _memory() -> void:
	fresh()
	var foe := enemy(&"raider", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -15.0))
	check(await reaches(foe, APPROACH, 1.0), "it comes closer")
	hero.position = Vector3(0.0, 0.0, 80.0)
	check(await reaches(foe, INVESTIGATE, 1.0), "it goes to look when the target is out of sight")
	check(foe.senses.lead().distance_to(Vector3(0.0, 0.0, -15.0)) < 0.5, "it remembers the last place")
	await ticks(300)
	check(foe.brain.state == INVESTIGATE, "it still looks after 5 s")
	await ticks(75)
	check(foe.brain.state == PATROL and not foe.senses.has_lead(), "it forgets after 6 s")


func _wakes() -> void:
	fresh()
	var foe := enemy(&"raider", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, 12.0))
	await ticks(20)
	strike(hero, foe, 1.0)
	await ticks(2)
	check(foe.brain.state == INVESTIGATE, "a hit from behind wakes it")
	check(await reaches(foe, APPROACH, 3.0), "it turns and finds the attacker")
	fresh()
	foe = enemy(&"raider", Vector3.ZERO)
	var other := enemy(&"raider", Vector3(0.0, 0.0, 10.0), PI, &"other")
	var far := enemy(&"raider", Vector3(0.0, 0.0, -30.0), 0.0, &"other")
	hero = fighter(Vector3(0.0, 0.0, 12.0))
	strike(hero, other, 1.0)
	await ticks(2)
	check(foe.brain.state == INVESTIGATE, "a fight nearby wakes it")
	check(far.brain.state == PATROL, "a fight far away doesn't")


func _leash() -> void:
	fresh(400.0)
	var foe := enemy(&"raider", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -14.0))
	await reaches(foe, APPROACH, 1.0)
	var furthest := 0.0
	var turned_back := false
	for i in 60 * 25:
		hero.position.z = foe.position.z - 9.0
		await physics_frame
		furthest = maxf(furthest, foe.from_home())
		if foe.brain.going_home():
			turned_back = true
			break
	check(turned_back and furthest > 44.0 and furthest < 46.5, "it turns back after 45 m, went %.1f" % furthest)
	check(foe.brain.state == PATROL, "it gives up the chase")
	hero.position.z = -150.0
	check(await until(func() -> bool: return foe.from_home() < 2.5, 15.0), "it walks back to its place")
	await ticks(10)
	check(not foe.brain.going_home(), "it is on guard again")


func _stagger() -> void:
	fresh()
	var foe := enemy(&"raider", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -4.0))
	hero.facing = foe
	hero.countering = true
	check(await reaches(foe, STAGGERED, 15.0), "a counter staggers it")
	var lasted := 0
	while foe.brain.state == STAGGERED:
		lasted += 1
		await physics_frame
	check(absi(lasted - 72) <= 2, "for 1.2 s, was %d ticks" % lasted)
	check(foe.brain.state == CIRCLE and not foe.executor.busy(), "and it goes on circling")
	hero.countering = false
	await reaches(foe, TELEGRAPH, 15.0)
	strike(hero, foe, 1.0, 1.0)
	await ticks(1)
	check(foe.brain.state == TELEGRAPH, "a light hit doesn't interrupt it")
	strike(hero, foe, 1.0, 500.0)
	check(foe.brain.state == STAGGERED and not foe.executor.busy(), "a broken poise does")


func _target_falls() -> void:
	fresh()
	var foe := enemy(&"raider", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -4.0), 10.0)
	check(await until(func() -> bool: return hero.combatant.health <= 0.0, 15.0), "it brings the target to its knees")
	check(await reaches(foe, PATROL, 4.0), "and leaves it alone then")
	await ticks(240)
	check(foe.brain.state == PATROL, "for good")
	hero.free()
	await ticks(10)
	check(foe.brain.state == PATROL, "a target that is gone does no harm")
