extends "res://tests/fixtures/enemies/boss_test.gd"


func run() -> void:
	listen()
	await _raiders()
	await _second_phase()
	await _boulder()
	await _charge()
	await _slams()
	finish("enemy_vikataksha")


func _sent() -> Array:
	return world.get_children().filter(func(node: Node) -> bool: return node.get("kind") == &"raider")


func _raiders() -> void:
	fresh()
	var foe := enemy(&"vikataksha", Vector3.ZERO, 0.0, &"vikataksha")
	var hero := fighter(Vector3(0.0, 0.0, -9.0))
	check(await until(func() -> bool: return _sent().size() == 2, 5.0), "he sends two raiders")
	for raider: Node in _sent():
		check(raider.encounter_id == &"vikataksha" and not raider.reward, "of his own encounter, without a shard")
	await ticks(60)
	var nearer := _sent().filter(func(raider: Node3D) -> bool: return raider.senses.target == hero)
	check(nearer.size() == 2, "they go for the player")
	for raider: Node in _sent():
		strike(hero, raider, 5000.0)
	await ticks(60 * 8)
	check(_sent().is_empty(), "he sends them once")
	# When he falls, they fall with him.
	fresh()
	foe = enemy(&"vikataksha", Vector3.ZERO, 0.0, &"vikataksha")
	hero = fighter(Vector3(0.0, 0.0, -9.0))
	await until(func() -> bool: return _sent().size() == 2, 5.0)
	var shards := [0]
	var on_item := func(_id: StringName, amount: int) -> void: shards[0] += amount
	events.item_collected.connect(on_item)
	var out := [0]
	foe.out_of_fight.connect(func(_who: Node) -> void: out[0] += 1)
	strike(hero, foe, 50000.0)
	check(foe.brain.state == DEFEATED and out[0] == 1 and shards[0] == 1, "he falls to ash, with one shard")
	check(_sent().all(func(raider: Node) -> bool: return raider.brain.state == DEFEATED), "his raiders fall with him")
	await ticks(130)
	check(not is_instance_valid(foe) and _sent().is_empty(), "all gone")
	events.item_collected.disconnect(on_item)
	# When he is taken away, they go too.
	fresh()
	foe = enemy(&"vikataksha", Vector3.ZERO)
	fighter(Vector3(0.0, 0.0, -9.0))
	await until(func() -> bool: return _sent().size() == 2, 5.0)
	foe.queue_free()
	await ticks(3)
	check(_sent().is_empty(), "nobody stays behind without him")
	# On a narrow ledge they still stand on something.
	fresh(0.0)
	block(Vector3(0.0, -5.0, -5.0), Vector3(2.5, 10.0, 14.0))
	foe = enemy(&"vikataksha", Vector3.ZERO)
	fighter(Vector3(0.0, 0.0, -9.0))
	await until(func() -> bool: return _sent().size() == 2, 5.0)
	await ticks(60)
	check(_sent().size() == 2 and _sent().all(func(raider: Node3D) -> bool: return raider.position.y > -0.5), "they don't appear over a drop")


func _second_phase() -> void:
	fresh()
	bar.clear()
	var moods: Array[StringName] = []
	var on_mood := func(id: StringName, _seconds: float) -> void: moods.append(id)
	events.mood_requested.connect(on_mood)
	var foe := enemy(&"vikataksha", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -5.0))
	await until(func() -> bool: return _sent().size() == 2, 5.0)
	await reaches(foe, TELEGRAPH, 20.0)
	weaken(foe, 0.51)
	strike(hero, foe, 20.0)
	check(foe.brain.state == TELEGRAPH and moods.is_empty(), "the change waits for the attack to end")
	check(await reaches(foe, ROAR, 4.0), "then he roars")
	check(moods == ([&"storm"] as Array[StringName]) and said(&"phase") == 1, "the storm comes once")
	await ticks(60 * 15)
	check(said(&"phase") == 1 and moods.size() == 1, "and only once")
	events.mood_requested.disconnect(on_mood)


## Thrown at one who stands there, and countered back.
func _boulder() -> void:
	for countering: bool in [false, true]:
		fresh()
		var foe := enemy(&"vikataksha", Vector3.ZERO)
		foe.brain._called = true
		only(foe, ["vikataksha_throw"])
		foe.data.ring = 8.0
		var hero := fighter(Vector3(0.0, 0.0, -9.0))
		hero.facing = foe
		hero.countering = countering
		var blows: Array[Array] = []
		var on_blow := func(outcome: Dictionary) -> void: blows.append([outcome.strike, outcome.target_id, outcome.result])
		events.combat_outcome.connect(on_blow)
		await reaches(foe, STRIKE, 15.0)
		var health: float = foe.combatant.health
		await until(func() -> bool: return blows.size() > int(countering), 4.0)
		var hero_id := hero.get_instance_id()
		if countering:
			check(blows == ([[&"boulder", hero_id, &"parried"], [&"boulder", foe.get_instance_id(), &"hit"]] as Array[Array]), "a boulder comes back: %s" % [blows])
			check(foe.combatant.health < health, "and hurts him")
		else:
			check(blows == ([[&"boulder", hero_id, &"hit"]] as Array[Array]), "a boulder and nothing else hits: %s" % [blows])
		events.combat_outcome.disconnect(on_blow)
	# One in the air when he falls doesn't reach anybody.
	fresh()
	var last := enemy(&"vikataksha", Vector3.ZERO)
	last.brain._called = true
	only(last, ["vikataksha_throw"])
	last.data.ring = 12.0
	var winner := fighter(Vector3(0.0, 0.0, -13.0))
	await reaches(last, STRIKE, 15.0)
	await ticks(2)
	check(world.has_node(^"Boulder"), "a boulder is on its way")
	strike(winner, last, 50000.0)
	await ticks(90)
	check(winner.combatant.health == winner.combatant.max_health, "it is gone with him")
	# An ally steps between, on a layer it can't hit: before the windup and in the middle of it.
	for when: int in [APPROACH, TELEGRAPH]:
		fresh()
		var thrower := enemy(&"vikataksha", Vector3.ZERO)
		thrower.brain._called = true
		only(thrower, ["vikataksha_throw"])
		thrower.data.ring = 9.0
		var aimed := fighter(Vector3(0.0, 0.0, -10.0))
		await until(func() -> bool: return thrower.brain.state == when and thrower.brain._attack.has("throws"), 15.0)
		await ticks(5 if when == TELEGRAPH else 0)
		var friend := fighter(thrower.position + thrower.global_basis.x * 2.5)
		friend.remove_from_group(&"player")
		friend.collision_layer = 8
		await reaches(thrower, STRIKE, 5.0)
		check(thrower.senses.target == aimed, "state %d: he keeps to the player" % when)
		await ticks(1)
		check(world.has_node(^"Boulder") and world.get_node(^"Boulder")._target == aimed, "state %d: the boulder flies at the player" % when)
		await ticks(60)
		check(aimed.combatant.health < aimed.combatant.max_health, "state %d: and hits" % when)
		check(await until(func() -> bool: return thrower.senses.target == friend, 3.0), "state %d: afterwards he is free to turn to the nearer one" % when)
	# Out of sight at the moment of release, there is nothing to throw at.
	for hidden: String in ["behind cover", "far away", "in sight"]:
		fresh()
		var thrower := enemy(&"vikataksha", Vector3.ZERO)
		thrower.brain._called = true
		only(thrower, ["vikataksha_throw"])
		thrower.data.ring = 9.0
		var aimed := fighter(Vector3(0.0, 0.0, -10.0))
		await reaches(thrower, TELEGRAPH, 15.0)
		await ticks(44)
		if hidden == "behind cover":
			block((thrower.position + aimed.position) * 0.5 + Vector3.UP * 3.0, Vector3(12.0, 6.0, 0.4))
		elif hidden == "far away":
			aimed.position = thrower.position + Vector3(0.0, 0.0, -60.0)
		await reaches(thrower, STRIKE, 2.0)
		await ticks(1)
		check(world.has_node(^"Boulder") == (hidden == "in sight"), "a boulder only at a player he sees: %s" % hidden)
		check(thrower.senses.hold, "he holds on to his target")
		strike(aimed, thrower, 50000.0)
		check(not thrower.senses.hold, "and lets go when he falls")
	# An ally in front of him gets no boulder: it would fly through.
	fresh()
	var foe := enemy(&"vikataksha", Vector3.ZERO)
	foe.brain._called = true
	foe.brain._change_phase()
	var ally := fighter(Vector3(0.0, 0.0, -7.0))
	ally.remove_from_group(&"player")
	await ticks(120)
	check(not foe.brain._opens(attack_named(foe, "vikataksha_throw")) and foe.senses.target == ally, "no boulder at an ally")
	ally.add_to_group(&"player")
	check(foe.brain._opens(attack_named(foe, "vikataksha_throw")), "but at the player")


func _charge() -> void:
	fresh()
	var foe := enemy(&"vikataksha", Vector3.ZERO)
	foe.brain._called = true
	only(foe, ["vikataksha_charge"])
	foe.data.ring = 9.0
	var hero := fighter(Vector3(0.0, 0.0, -10.0))
	await reaches(foe, TELEGRAPH, 15.0)
	var start := foe.position
	await reaches(foe, STRIKE, 2.0)
	check(foe.position.distance_to(start) < 1.0, "he stands still while he makes ready")
	hero.position.x += 4.0
	await reaches(foe, RECOVER, 3.0)
	check(foe.position.distance_to(start) > 6.0, "then he charges %.1f m" % foe.position.distance_to(start))
	check(hero.combatant.health == hero.combatant.max_health, "and misses one who steps aside")
	# Towards a drop, a wall and one who stands behind the wall.
	fresh(0.0)
	block(Vector3(0.0, -5.0, 0.0), Vector3(20.0, 10.0, 20.0))
	block(Vector3(0.0, -5.0, -20.0), Vector3(20.0, 10.0, 12.0))
	foe = enemy(&"vikataksha", Vector3(0.0, 0.0, -5.0))
	foe.brain._called = true
	only(foe, ["vikataksha_charge"])
	foe.data.ring = 9.0
	fighter(Vector3(0.0, 0.0, -15.0))
	var charges := [0]
	foe.brain.changed.connect(func(_from: int, to: int) -> void: charges[0] += int(to == STRIKE))
	var lowest := 0.0
	for i in 60 * 14:
		await physics_frame
		lowest = minf(lowest, foe.position.y)
	check(charges[0] > 0 and lowest > -0.5, "%d charges at a deep gap, lowest %.1f" % [charges[0], lowest])
	fresh()
	foe = enemy(&"vikataksha", Vector3.ZERO)
	foe.brain._called = true
	only(foe, ["vikataksha_charge"])
	foe.data.ring = 9.0
	hero = fighter(Vector3(0.0, 0.0, -8.0))
	await reaches(foe, TELEGRAPH, 15.0)
	var middle: Vector3 = (foe.position * 0.15 + hero.position * 0.85) + Vector3.UP * 2.0
	block(middle, Vector3(14.0, 4.0, 0.2)).look_at(Vector3(hero.position.x, 2.0, hero.position.z))
	await reaches(foe, RECOVER, 4.0)
	check(hero.combatant.health == hero.combatant.max_health, "a charge doesn't strike through a wall")


func _slams() -> void:
	fresh()
	var foe := enemy(&"vikataksha", Vector3.ZERO)
	foe.brain._called = true
	only(foe, ["vikataksha_slam_1"])
	foe.data.ring = 3.5
	fighter(Vector3(0.0, 0.0, -3.0))
	var signs := [0]
	var rings := [0]
	var on_sign := func(_actor: Node3D, _seconds: float, heavy: bool) -> void: signs[0] += int(heavy)
	var on_node := func(node: Node) -> void: rings[0] += int(node.get_script() == load("res://actors/enemies/shock_ring.gd"))
	events.telegraph.connect(on_sign)
	world.child_entered_tree.connect(on_node)
	await reaches(foe, TELEGRAPH, 15.0)
	await until(func() -> bool: return foe.brain.state == CIRCLE, 8.0)
	check(signs[0] == 3, "three slams, each with its sign, were %d" % signs[0])
	check(rings[0] == 1, "the last one sends a ring")
	events.telegraph.disconnect(on_sign)
