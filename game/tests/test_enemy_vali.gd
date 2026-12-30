extends "res://tests/fixtures/enemies/boss_test.gd"

var story: Array[StringName] = []


func run() -> void:
	listen()
	events.story_event.connect(func(id: StringName) -> void: story.append(id))
	await _second_phase()
	await _staggered_at_the_change()
	await _chains()
	await _grab()
	await _leap()
	await _ring()
	await _ring_edge()
	await _limit()
	await _both_kneel()
	await _marks()
	await _tiny()
	finish("enemy_vali")


## Struck below the mark in the middle of an attack: he finishes it, roars once and fights on in the new way.
func _second_phase() -> void:
	fresh()
	bar.clear()
	var foe := enemy(&"vali", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -5.0))
	await reaches(foe, TELEGRAPH, 15.0)
	var path: Array[int] = []
	foe.brain.changed.connect(func(_from: int, to: int) -> void: path.append(to))
	weaken(foe, 0.56)
	strike(hero, foe, 10.0)
	check(said(&"phase") == 0 and foe.brain.state == TELEGRAPH, "the change waits for the attack to end")
	check(await reaches(foe, ROAR, 4.0), "then he roars")
	check(path == ([STRIKE, RECOVER, CIRCLE, ROAR] as Array[int]), "after his recovery and nothing else: %s" % [path])
	var lasted := 0
	var health: float = foe.combatant.health
	while foe.brain.state == ROAR:
		lasted += 1
		check(strike(hero, foe, 10.0, 500.0) == &"ignored", "nothing hurts him in the roar") if lasted % 30 == 0 else null
		await physics_frame
	check(absi(lasted - 90) <= 2, "the roar takes 1.5 s, was %d ticks" % lasted)
	check(foe.combatant.health == health and not foe.combatant.immune, "after it he can be hurt again")
	for i in 60 * 12:
		await physics_frame
		foe.combatant.health = foe.combatant.max_health * (0.3 if i % 200 < 100 else 0.9)
	check(said(&"phase") == 1 and path.count(ROAR) == 1, "the phase switches once")
	check(foe.data.attacks[0].id == "vali_rain_1", "with the new attacks")
	var next := enemy(&"vali", Vector3(20.0, 0.0, 0.0))
	check(next.brain.phase == 1 and next.data.attacks[0].id == "vali_fist", "a fresh Vali begins in the first phase")


func _staggered_at_the_change() -> void:
	fresh()
	var foe := enemy(&"vali", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -5.0))
	await reaches(foe, TELEGRAPH, 15.0)
	weaken(foe, 0.56)
	strike(hero, foe, 10.0, 500.0)
	check(foe.brain.state == STAGGERED, "a broken poise interrupts him")
	await ticks(20)
	check(foe.brain.state == STAGGERED, "no roar out of a stagger")
	check(await reaches(foe, ROAR, 1.0), "but after it")


func _chains() -> void:
	for row: Array in [["vali_fist", 2], ["vali_rain_1", 4]]:
		fresh()
		var foe := enemy(&"vali", Vector3.ZERO)
		only(foe, [row[0]])
		fighter(Vector3(0.0, 0.0, -4.0))
		var signs := [0]
		var on_sign := func(_actor: Node3D, _seconds: float, _heavy: bool) -> void: signs[0] += 1
		events.telegraph.connect(on_sign)
		await reaches(foe, TELEGRAPH, 15.0)
		var kept := [true]
		while foe.brain.state in [TELEGRAPH, STRIKE, RECOVER]:
			kept[0] = kept[0] and foe.director().holds(foe)
			await physics_frame
		check(signs[0] == row[1], "%s is a row of %d, each with its sign, was %d" % [row[0], row[1], signs[0]])
		check(kept[0] and not foe.director().holds(foe), "one permission for the whole row, given back after it")
		events.telegraph.disconnect(on_sign)


func _grab() -> void:
	fresh()
	var foe := enemy(&"vali", Vector3.ZERO)
	only(foe, ["vali_grab"])
	var hero := fighter(Vector3(0.0, 0.0, -4.0))
	hero.facing = foe
	hero.countering = true
	await reaches(foe, TELEGRAPH, 15.0)
	await reaches(foe, RECOVER, 3.0)
	check(foe.brain.state == RECOVER, "a grab can't be countered")
	hero.countering = false
	hero.combatant.set_guard(false)
	await reaches(foe, TELEGRAPH, 15.0)
	await reaches(foe, RECOVER, 3.0)
	check(hero.combatant.is_staggered(), "it leaves the other one helpless for a moment")


func _leap() -> void:
	fresh()
	var foe := enemy(&"vali", Vector3.ZERO)
	only(foe, ["vali_leap"])
	var hero := fighter(Vector3(0.0, 0.0, -7.5))
	foe.data.ring = 7.5
	await reaches(foe, TELEGRAPH, 15.0)
	var from := flat(foe, hero)
	var highest := 0.0
	while foe.brain.state == TELEGRAPH:
		highest = maxf(highest, foe.position.y)
		await physics_frame
	await ticks(1)
	check(highest > 0.8, "he leaps, %.2f m high" % highest)
	check(foe.is_on_floor(), "and lands with the blow")
	check(from - flat(foe, hero) > 3.0, "%.1f m nearer" % (from - flat(foe, hero)))
	# Over a gap that is too deep, and at its edge.
	fresh(0.0)
	block(Vector3(0.0, -5.0, 0.0), Vector3(20.0, 10.0, 20.0))
	block(Vector3(0.0, -5.0, -18.0), Vector3(20.0, 10.0, 10.0))
	foe = enemy(&"vali", Vector3(0.0, 0.0, -7.0))
	only(foe, ["vali_leap"])
	foe.data.ring = 7.5
	fighter(Vector3(0.0, 0.0, -14.5))
	var leaps := [0]
	foe.brain.changed.connect(func(_from: int, to: int) -> void: leaps[0] += int(to == STRIKE))
	var lowest := 0.0
	for i in 60 * 12:
		await physics_frame
		lowest = minf(lowest, foe.position.y)
	check(leaps[0] > 1 and lowest > -0.5, "%d leaps at a deep gap, lowest %.1f" % [leaps[0], lowest])


## Three stand around him: one on the ground, one in the air, one behind a wall. And one on the ground jumps too late.
func _ring() -> void:
	fresh()
	var foe := enemy(&"vali", Vector3.ZERO)
	only(foe, ["vali_slam"])
	var bait := fighter(Vector3(0.0, 0.0, -3.0))
	await reaches(foe, TELEGRAPH, 15.0)
	var stands := fighter(foe.position + Vector3(5.0, 0.0, 0.0))
	var jumps := fighter(foe.position + Vector3(-5.0, 0.0, 0.0))
	var hides := fighter(foe.position + Vector3(0.0, 0.0, 6.0))
	block(foe.position + Vector3(0.0, 2.0, 4.0), Vector3(6.0, 4.0, 0.4))
	var blows: Array[Array] = []
	var on_blow := func(outcome: Dictionary) -> void:
		if outcome.strike == &"ground_shock":
			blows.append([outcome.target_id, outcome.result])
	events.combat_outcome.connect(on_blow)
	jumps.position.y = 1.0
	var just := fighter(foe.position + Vector3(-4.0, 0.35, 4.0))
	var low := fighter(foe.position + Vector3(4.0, 0.3, 4.0))
	await reaches(foe, RECOVER, 3.0)
	await ticks(90)
	check(blows.count([stands.get_instance_id(), &"hit"]) == 1, "the ring hits who stands there, once")
	check(stands.combatant.health == stands.combatant.max_health - 14.0, "with its damage")
	check(jumps.combatant.health == jumps.combatant.max_health, "it passes under who is in the air")
	check(just.combatant.health == just.combatant.max_health, "0.35 m is high enough")
	check(low.combatant.health < low.combatant.max_health, "0.3 m is not")
	check(hides.combatant.health == hides.combatant.max_health, "it doesn't pass through a wall")
	check(blows.filter(func(row: Array) -> bool: return row[0] == bait.get_instance_id()).size() <= 1, "nobody twice")
	check(world.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node.get_script() == load("res://actors/enemies/shock_ring.gd")).is_empty(), "the ring is gone afterwards")
	events.combat_outcome.disconnect(on_blow)


func _ring_edge() -> void:
	fresh()
	var foe := enemy(&"vali", Vector3.ZERO)
	foe.set_physics_process(false)
	var edge := fighter(Vector3(9.0, 0.0, 0.0))
	var beyond := fighter(Vector3(-9.02, 0.0, 0.0))
	var ring: Node3D = load("res://actors/enemies/shock_ring.gd").new()
	ring.source = foe
	ring.wave = attack_named(foe, "vali_slam").ring
	world.add_child(ring)
	await ticks(55)
	check(edge.combatant.health < edge.combatant.max_health, "the shock reaches its stated radius")
	check(beyond.combatant.health == beyond.combatant.max_health, "the last tick cannot overshoot the radius")


func _limit() -> void:
	for blow: String in ["one", "many", "in a leap"]:
		fresh()
		bar.clear()
		story.clear()
		var fallen := [0, 0]
		var on_fallen := func(_kind: StringName, _id: StringName) -> void: fallen[0] += 1
		var on_item := func(_id: StringName, _amount: int) -> void: fallen[1] += 1
		events.actor_defeated.connect(on_fallen)
		events.item_collected.connect(on_item)
		var foe := enemy(&"vali", Vector3.ZERO, 0.0, &"vali_duel")
		if blow == "in a leap":
			only(foe, ["vali_leap"])
			foe.data.ring = 7.5
		var hero := fighter(Vector3(0.0, 0.0, -7.0))
		var least: float = foe.combatant.max_health * 0.12
		var out: Array = []
		foe.out_of_fight.connect(func(_who: Node) -> void: out.append(story.count(&"vali_arrow")))
		await reaches(foe, TELEGRAPH, 15.0)
		if blow == "in a leap":
			await until(func() -> bool: return foe.position.y > 0.5, 2.0)
		var lowest := INF
		for i in 90:
			strike(hero, foe, 50000.0 if blow != "many" else 13.0, 30.0, i % 3 == 0)
			lowest = minf(lowest, foe.combatant.health)
			await physics_frame
		await ticks(120)
		if blow == "many":  # The roar keeps him from harm for a while.
			for i in 120:
				strike(hero, foe, 13.0)
				lowest = minf(lowest, foe.combatant.health)
				await physics_frame
		check(absf(lowest - least) < 0.1, "%s: never below his limit of %.1f, was %.2f" % [blow, least, lowest])
		check(foe.brain.state == YIELDED and not foe.combatant.is_defeated(), "%s: he yields and is not defeated" % blow)
		check(story == ([&"vali_arrow"] as Array[StringName]) and out == [1], "%s: one arrow, and it comes first" % blow)
		check(fallen == [0, 0], "%s: no defeat, no shard" % blow)
		check(said(&"shown") == 1 and said(&"hidden") == 1, "%s: his bar goes" % blow)
		check(foe.position.y < 0.1 and not foe.executor.busy() and not foe.director().holds(foe), "%s: he kneels on the ground" % blow)
		check(not foe.is_in_group(&"combatant") and foe.is_in_group(&"hidden_in_cinematics"), "%s: nobody can strike him now" % blow)
		check(foe.find_children("*", "CPUParticles3D", true, false).is_empty(), "%s: no ash" % blow)
		events.encounter_cleared.emit(&"other")
		await ticks(200)
		check(is_instance_valid(foe) and foe.visible, "%s: he stays" % blow)
		events.encounter_cleared.emit(&"vali_duel")
		await ticks(200)
		check(not is_instance_valid(foe) and out.size() == 1, "%s: until the duel is over" % blow)
		events.actor_defeated.disconnect(on_fallen)
		events.item_collected.disconnect(on_item)


## The player kneels in the tick of the last blow: he is taken away, and no arrow flies.
func _both_kneel() -> void:
	fresh()
	bar.clear()
	story.clear()
	var foe := enemy(&"vali", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -5.0))
	await reaches(foe, APPROACH, 5.0)
	await ticks(2)
	var out := [0]
	foe.out_of_fight.connect(func(_who: Node) -> void: out[0] += 1)
	strike(hero, foe, 50000.0)
	foe.queue_free()
	foe._physics_process(1.0 / 60.0)
	await ticks(3)
	check(story.is_empty() and out[0] == 0 and said(&"hidden") == 1, "no arrow for a duel that begins again")


## Exactly at a mark is not below it. The next blow is.
func _marks() -> void:
	fresh()
	bar.clear()
	story.clear()
	var foe := enemy(&"vali", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -30.0))
	await reaches(foe, APPROACH, 5.0)
	strike(hero, foe, 189.0)
	await ticks(3)
	check(absf(foe.combatant.health - 231.0) < 0.0001 and said(&"phase") == 0, "at 55 % he is still in the first phase")
	strike(hero, foe, 0.1)
	check(await until(func() -> bool: return said(&"phase") == 1, 5.0), "below it he changes")
	await until(func() -> bool: return not foe.combatant.immune, 3.0)
	strike(hero, foe, foe.combatant.health - 50.405)
	await ticks(3)
	check(foe.brain.state != YIELDED and story.is_empty(), "just above 12 % he fights on")
	strike(hero, foe, foe.combatant.health - 50.4)
	await ticks(3)
	check(absf(foe.combatant.health - 50.4) < 0.0001 and foe.brain.state != YIELDED, "at 12 % too")
	strike(hero, foe, 0.0)
	await ticks(3)
	check(foe.brain.state != YIELDED, "a blow without damage changes nothing")
	strike(hero, foe, 0.1)
	await ticks(3)
	check(foe.brain.state == YIELDED and story.size() == 1 and foe.combatant.health > 50.399, "the smallest blow after that makes him yield")


## No blow is too small for the limit, wherever it finds him.
func _tiny() -> void:
	var least := 420.0 * 0.12
	for row: Array in [
			[420.0, [369.6005], true], [420.0, [369.6], false], [420.0, [369.5995], false], [420.0, [369.5995, 0.0005, 0.0005], true],
			[50.4, [0.001], true], [50.4, [0.0000001], true], [50.4, [0.0, 0.0, 0.0], false], [50.4005, [0.0004], false], [50.4005, [0.0006], true],
			[50.45, [0.001], true]]:
		fresh()
		story.clear()
		var fallen := [0]
		var on_fallen := func(_kind: StringName, _id: StringName) -> void: fallen[0] += 1
		events.actor_defeated.connect(on_fallen)
		var foe := enemy(&"vali", Vector3.ZERO)
		var hero := fighter(Vector3(0.0, 0.0, -30.0))
		await ticks(3)
		foe.combatant.health = row[0]
		foe.brain.phase = 2  # Or his roar would shield him.
		var out := [0]
		foe.out_of_fight.connect(func(_who: Node) -> void: out[0] += 1)
		for damage: float in row[1]:
			strike(hero, foe, damage)
		var lowest: float = foe.combatant.health
		if row[0] == 50.45:  # Many of them, in one tick and one after the other.
			for i in 200:
				strike(hero, foe, 0.001)
				lowest = minf(lowest, foe.combatant.health)
				if i % 4 == 0:
					await physics_frame
		await ticks(3)
		check(lowest >= least and foe.combatant.health >= least, "%s: never below his limit, was %.17f" % [row, lowest])
		check((foe.brain.state == YIELDED) == row[2] and out[0] == int(row[2]) and story.size() == int(row[2]), "%s: he %s" % [row, "yields once" if row[2] else "fights on"])
		if row[2]:
			check(foe.combatant.health == least, "%s: exactly at his limit" % [row])
			for i in 5:
				check(strike(hero, foe, 50.0) == &"ignored", "nothing more hurts him")
		check(fallen[0] == 0, "%s: never defeated" % [row])
		events.actor_defeated.disconnect(on_fallen)
