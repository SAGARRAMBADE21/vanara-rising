extends SceneTree
## Health, stamina, poise, guard, counter and dodge, without any strike executor.

var checks := 0
var failed := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failed += 1
		print("FAIL ", what)


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func fighter(team: StringName, at: Vector3, yaw := 0.0) -> Combatant:
	var body := CharacterBody3D.new()
	root.add_child(body)
	body.global_position = at
	body.rotation.y = yaw
	var made := Combatant.new()
	made.team = team
	body.add_child(made)
	return made


func strike(heavy := false, parryable := true) -> AttackDef:
	var def := AttackDef.new()
	def.id = &"test"
	def.heavy = heavy
	def.parryable = parryable
	def.poise = 10.0
	def.knockback = 4.0
	return def


func hit(attacker: Combatant, def: AttackDef, damage := 10.0) -> Dictionary:
	return {"attacker": attacker, "strike": def, "damage": damage, "position": Vector3.ZERO}


func _initialize() -> void:
	await process_frame
	# The enemy stands in front of the player and looks at them.
	var me := fighter(&"vanara", Vector3.ZERO)
	var foe := fighter(&"rakshasa", Vector3(0, 0, -2), PI)
	var light := strike()
	await ticks(1)

	check(me.receive(hit(me, light)) == &"ignored", "own strike is ignored")
	foe.team = &"vanara"
	check(me.receive(hit(foe, light)) == &"ignored", "team mate is ignored")
	foe.team = &"rakshasa"
	me.immune = true
	me.start_dodge()
	me.set_guard(true)
	await ticks(2)
	check(me.receive(hit(foe, light)) == &"ignored", "ignored comes before dodged")
	me.immune = false
	check(me.receive(hit(foe, light)) == &"dodged", "dodged comes before parried")
	me.revive()
	me.set_guard(true)
	check(me.receive(hit(foe, light)) == &"parried", "parried comes before blocked")
	check(me.health == 100.0, "nothing so far has hurt")

	# Dodge: ticks 2 to 14, both included.
	for row: Array in [[0, &"hit"], [1, &"hit"], [2, &"dodged"], [14, &"dodged"], [15, &"hit"]]:
		me.revive()
		me.start_dodge()
		await ticks(row[0])
		check(me.receive(hit(foe, light)) == row[1], "dodge on tick %d" % row[0])

	# Counter: guard pressed up to 9 ticks before contact, held or let go.
	for row: Array in [[0, true, &"parried"], [9, true, &"parried"], [10, true, &"blocked"], [9, false, &"parried"], [10, false, &"hit"]]:
		me.revive()
		foe.revive()
		me.set_guard(true)
		me.set_guard(row[1])
		await ticks(row[0])
		check(me.receive(hit(foe, light)) == row[2], "counter %d ticks after the press, held %s" % [row[0], row[1]])

	# A guard that stays down does not open the window again.
	me.revive()
	for i in 12:
		me.set_guard(true)
		await ticks(1)
	check(me.receive(hit(foe, light)) == &"blocked", "holding is not pressing")

	# What a counter gives.
	me.revive()
	foe.revive()
	me.spend_stamina(60.0)
	var stagger_times: Array[float] = []
	foe.staggered.connect(func(seconds: float) -> void: stagger_times.append(seconds))
	me.set_guard(true)
	me.receive(hit(foe, light))
	check(me.stamina == 60.0, "a counter gives 20 stamina back")
	check(stagger_times == [1.2], "a counter staggers the attacker once for 1.2 s")
	await ticks(71)
	check(foe.is_staggered() and not foe.can_act(), "still staggered on tick 71")
	await ticks(1)
	check(foe.can_act(), "free again after 72 ticks")

	# Only from the front, and not against a strike that cannot be countered.
	me.revive()
	(me.get_parent() as Node3D).rotation.y = PI
	me.set_guard(true)
	check(me.receive(hit(foe, light)) == &"hit", "no counter and no block from behind")
	(me.get_parent() as Node3D).rotation.y = 0.0
	me.revive()
	me.set_guard(true)
	check(me.receive(hit(foe, strike(true, false))) == &"blocked", "not parryable is blocked")

	# Block and guard break.
	me.revive()
	me.set_guard(true)
	await ticks(10)
	me.receive(hit(foe, light, 30.0))
	check(me.stamina == 70.0 and me.health == 100.0, "a block costs stamina, not health")
	me.receive(hit(foe, light, 70.0))
	check(me.stamina == 0.0 and not me.is_staggered(), "stamina that is just enough holds the guard")
	me.receive(hit(foe, light, 5.0))
	check(me.is_staggered() and not me.is_guarding(), "guard break staggers")
	me.set_guard(false)
	me.set_guard(true)
	check(me.receive(hit(foe, light)) == &"hit", "no guard while staggered")
	while me.is_staggered():
		me.set_guard(true)
		await ticks(1)
	check(me.receive(hit(foe, light)) == &"blocked", "a press during the stagger opens no counter")

	# Stamina: all or nothing, returns after 0.8 s.
	me.revive()
	check(not me.spend_stamina(101.0) and me.stamina == 100.0, "too little stamina spends nothing")
	check(me.spend_stamina(50.0) and me.stamina == 50.0, "stamina is spent once")
	await ticks(48)
	check(me.stamina == 50.0, "no stamina back within 0.8 s")
	await ticks(1)
	check(me.stamina > 50.0, "stamina returns after 0.8 s")

	# Poise. 30 poise, 10 for each blow.
	me.revive()
	var pushes: Array[Vector3] = []
	me.pushed.connect(func(velocity: Vector3) -> void: pushes.append(velocity))
	me.receive(hit(foe, light, 1.0))
	me.receive(hit(foe, light, 1.0))
	check(not me.is_staggered() and pushes.is_empty(), "light hits do not interrupt while poise lasts")
	me.receive(hit(foe, light, 1.0))
	check(me.is_staggered() and pushes.size() == 1, "the third light hit interrupts")
	check(pushes[0].is_equal_approx(Vector3(0, 0, 4)), "the push leads away from the attacker")
	me.revive()
	me.receive(hit(foe, strike(true), 1.0))
	check(pushes.size() == 2 and not me.is_staggered(), "a heavy hit always pushes")
	me.revive()
	me.receive(hit(foe, light, 1.0))
	await ticks(120)
	check(me.poise == me.max_poise, "poise returns after 2 s of peace")

	# Defeat.
	me.revive()
	var falls := [0]
	me.defeated.connect(func() -> void: falls[0] += 1)
	me.receive(hit(foe, light, 99.0))
	check(falls[0] == 0 and me.health == 1.0, "one health left is not a defeat")
	me.receive(hit(foe, light, 50.0))
	check(me.receive(hit(foe, light, 50.0)) == &"ignored", "the defeated are left alone")
	me.heal(50.0)
	check(falls[0] == 1 and me.health == 0.0 and me.is_defeated(), "defeated fires once and healing does not undo it")
	me.revive()
	check(me.health == 100.0 and me.can_act(), "revive gives full health")
	me.receive(hit(foe, light, 100.0))
	check(falls[0] == 2, "defeated fires again after a revive")

	# The blow that defeats pushes and takes poise like any other, and the push comes before the fall.
	me.revive()
	pushes.clear()
	falls[0] = 0
	var falls_at_push := [-1]
	me.pushed.connect(func(_velocity: Vector3) -> void: falls_at_push[0] = falls[0], CONNECT_ONE_SHOT)
	me.receive(hit(foe, strike(true), 100.0))
	check(pushes.size() == 1 and pushes[0].is_equal_approx(Vector3(0, 0, 4)), "a heavy blow that defeats pushes once")
	check(falls[0] == 1 and falls_at_push[0] == 0, "pushed first, then defeated once")
	check(me.poise == 20.0 and not me.is_staggered(), "it takes poise and does not stagger the fallen")
	me.revive()
	pushes.clear()
	me.receive(hit(foe, light, 100.0))
	check(pushes.is_empty(), "a light blow that defeats does not push while poise lasts")

	# The clocks stand still in a pause.
	me.revive()
	me.set_guard(true)
	paused = true
	await ticks(30)
	paused = false
	check(me.receive(hit(foe, light)) == &"parried", "a pause does not eat the counter window")

	if failed == 0:
		print("OK combat_combatant ", checks)
	quit(1 if failed else 0)
