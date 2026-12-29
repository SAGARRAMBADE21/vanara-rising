extends "res://tests/fixtures/enemies/enemy_test.gd"


func run() -> void:
	await _at_most_two()
	await _given_back()
	await _sides()
	await _pack()
	finish("enemy_director")


func _director() -> Node:
	return get_first_node_in_group(&"attack_director")


func _attacking(foes: Array) -> int:
	return foes.filter(func(foe: Node) -> bool: return foe.brain.state in [TELEGRAPH, STRIKE, RECOVER]).size()


func _at_most_two() -> void:
	fresh()
	var foes: Array = []
	for i in 6:
		foes.append(enemy([&"raider", &"spear"][i % 2], Vector3(i * 2.0 - 5.0, 0.0, 0.0)))
	fighter(Vector3(0.0, 0.0, -9.0))
	var most := 0
	var seen := {}
	for i in 60 * 30:
		await physics_frame
		most = maxi(most, _attacking(foes))
		for foe: Node in foes:
			if foe.brain.state == TELEGRAPH:
				seen[foe] = true
	check(most == 2, "two attack together and never more, was %d" % most)
	check(seen.size() == 6, "everybody gets a turn in 30 s, %d did" % seen.size())


## Two hold the permission, one of them loses it, and then a third gets it.
func _given_back() -> void:
	for reason: String in ["interruption", "despawn", "defeat", "timeout"]:
		fresh()
		var foes: Array = []
		for i in 3:
			foes.append(enemy(&"raider", Vector3(i * 3.0, 0.0, 0.0), PI))
		var hero := fighter(Vector3(0.0, 0.0, -20.0))
		await ticks(3)
		for foe: Node in foes:
			foe.set_physics_process(false)
		var director: Node = load("res://actors/enemies/attack_director.gd").of(world)
		check(director.request(foes[0]) and director.request(foes[1]), "%s: two are allowed" % reason)
		check(not director.request(foes[2]), "%s: a third is not" % reason)
		foes[0].brain.go(CIRCLE)
		director.request(foes[0])
		foes[0].brain.go(APPROACH)
		check(director.holds(foes[0]), "%s: it keeps the permission on its way in" % reason)
		match reason:
			"interruption":
				strike(hero, foes[0], 1.0, 500.0)
			"despawn":
				foes[0].queue_free()
				await ticks(2)
			"defeat":
				strike(hero, foes[0], 5000.0)
			"timeout":
				await ticks(int(director.GRANT * 60.0) + 2)
				check(director.attackers() == 0, "timeout: nobody holds it any more")
		check(director.request(foes[2]), "%s: the permission is free again" % reason)
	# A strike that never ends is broken off as well.
	fresh()
	var foe := enemy(&"raider", Vector3.ZERO)
	fighter(Vector3(0.0, 0.0, -4.0))
	await reaches(foe, TELEGRAPH, 15.0)
	_director().release(foe)
	await ticks(2)
	check(foe.brain.state == CIRCLE and not foe.executor.busy(), "without permission it stops the attack")


func _sides() -> void:
	fresh()
	var foes: Array = []
	for i in 8:
		foes.append(enemy(&"raider", Vector3(i * 1.6 - 5.6, 0.0, 0.0)))
	var hero := fighter(Vector3(0.0, 0.0, -10.0))
	await ticks(60 * 12)
	var taken := {}
	for foe: Node in foes:
		taken[_director().side(foe, hero).snappedf(0.01)] = true
	check(taken.size() == 8, "eight enemies take eight sides, took %d" % taken.size())
	var behind := foes.filter(func(foe: Node3D) -> bool: return foe.position.z < hero.position.z - 1.5)
	check(behind.size() >= 2, "they surround the target")


func _pack() -> void:
	fresh()
	var foes: Array = []
	for i in 3:
		foes.append(enemy(&"shade_wolf", Vector3(i * 2.0 - 2.0, 0.0, 0.0)))
	var hero := fighter(Vector3(0.0, 0.0, -9.0))
	var most := 0
	var together := 0
	var closest := INF
	var signs := [0]
	var bites := [0]
	var on_sign := func(_actor: Node3D, _seconds: float, _heavy: bool) -> void: signs[0] += 1
	events.telegraph.connect(on_sign)
	for foe: Node in foes:
		foe.brain.changed.connect(func(_from: int, to: int) -> void: bites[0] += int(to == TELEGRAPH))
	for i in 60 * 20:
		await physics_frame
		most = maxi(most, _attacking(foes))
		var feints := foes.filter(func(foe: Node) -> bool: return foe.brain.feinting())
		check(feints.size() <= 1, "one feint at a time") if feints.size() > 1 else null
		if feints.size() == 1 and _attacking(foes) == 1:
			together += 1
			closest = minf(closest, flat(feints[0], hero))
	check(most == 1, "a pack bites one at a time, was %d" % most)
	check(together > 60, "one feints while another bites")
	check(closest < 3.6, "a feint comes close, was %.1f" % closest)
	check(signs[0] == bites[0] and bites[0] > 3, "a feint is not announced as an attack")
	events.telegraph.disconnect(on_sign)
