extends "res://tests/test_player_move.gd"
## The player in a fight: chain, heavy, plunge, charge, dodge, guard, focus, kneeling, interaction.

const FAR := Vector3(0, 0, 60)

var outcomes: Array[Dictionary] = []
var mine: Combatant
var executor: Node


class Foe extends CharacterBody3D:
	var combatant := Combatant.new()

	func get_combatant() -> Combatant:
		return combatant


class Thing extends Area3D:
	var interact_id: StringName
	var prompt := "Look"
	var used := 0

	func interact(_by: Node) -> void:
		used += 1


func groups() -> void:
	mine = player.call(&"get_combatant")
	executor = player.get(&"_executor")
	events.connect(&"combat_outcome", func(outcome: Dictionary) -> void: outcomes.append(outcome))
	await chain()
	await lunges()
	await heavy()
	await plunge()
	await shoulder()
	await dodges()
	await guards()
	await reactions()
	await focus()
	await kneel()
	await reach()
	await fight_rates()


func foe(at: Vector3, health := 1000.0) -> Foe:
	var made := Foe.new()
	made.collision_layer = 4
	made.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.height = 2.0
	shape.shape.radius = 0.42
	shape.position.y = 1.0
	made.add_child(shape)
	made.combatant.team = &"rakshasa"
	made.combatant.max_health = health
	made.combatant.max_poise = 1000.0
	made.add_child(made.combatant)
	made.add_to_group(&"combatant")
	made.position = at
	root.add_child(made)
	return made


func blow(damage: float, poise := 0.0, heavy_blow := false) -> AttackDef:
	var def := AttackDef.new()
	def.damage = damage
	def.poise = poise
	def.heavy = heavy_blow
	def.knockback = 8.0
	return def


## What an enemy's executor does at contact.
func strike(from: Foe, def: AttackDef) -> StringName:
	var hit := {"attacker": from.combatant, "strike": def, "damage": def.damage, "position": player.global_position}
	var result: StringName = mine.receive(hit)
	events.emit_signal(&"combat_outcome", {"attacker_id": from.get_instance_id(), "target_id": player.get_instance_id(), "strike": def.id,
			"tick": 0, "position": hit["position"], "surface": &"flesh", "result": result, "damage": def.damage, "heavy": def.heavy})
	return result


func fresh(at := FAR) -> void:
	await place(at)
	mine.revive()
	rig.yaw = 0.0
	outcomes.clear()


func names() -> Array:
	return outcomes.map(func(row: Dictionary) -> StringName: return row["strike"])


func chain() -> void:
	var target := foe(FAR + Vector3(0, 0, -1.6))
	await fresh()
	for i in 4:
		await tap("attack_light", 2)
		await ticks(36)
	check(names() == [&"light_1", &"light_2", &"light_3", &"light_1"], "the chain runs one, two, three and starts again: %s" % [names()])
	await ticks(60)
	await tap("attack_light", 2)
	await ticks(36)
	check(outcomes[-1]["strike"] == &"light_1", "after a pause it starts at one")
	await fresh()
	# Ten ticks of buffer: strike one lasts 33 ticks.
	await tap("attack_light", 1)
	await ticks(26)
	await tap("attack_light", 1)
	await ticks(30)
	check(names() == [&"light_1", &"light_2"], "a press late in the strike is kept: %s" % [names()])
	await fresh()
	await tap("attack_light", 1)
	await ticks(10)
	await tap("attack_light", 1)
	await ticks(45)
	check(names() == [&"light_1"], "a press early in the strike is forgotten: %s" % [names()])
	await fresh()
	await tap("attack_light", 1)
	await ticks(3)
	check(mine.stamina == 92.0, "stamina is spent once: %s" % mine.stamina)
	mine.revive()
	mine.spend_stamina(95.0)
	await ticks(33)
	outcomes.clear()
	mine.spend_stamina(mine.stamina)
	await tap("attack_light", 1)
	await ticks(20)
	check(outcomes.is_empty(), "no strike without stamina")
	target.free()


func lunges() -> void:
	var target := foe(FAR + Vector3(2.7, 0, -2.7))
	await fresh()
	await tap("attack_light", 1)
	await ticks(33)
	check(outcomes.size() == 1, "reaches an enemy 3.8 m away who is not in front")
	check(player.global_position.distance_to(target.global_position) > 1.1, "and stops before it")
	target.position = FAR + Vector3(3.0, 0, -3.0)
	await fresh()
	await tap("attack_light", 1)
	await ticks(33)
	check(outcomes.is_empty() and player.global_position.x < 0.05, "an enemy 4.2 m away does not draw him")
	target.position = FAR + Vector3(0, 0, -2)
	var locked := foe(FAR + Vector3(0, 0, 3))
	await fresh()
	rig._set_lock(locked)
	await tap("attack_light", 1)
	await ticks(33)
	check(outcomes.size() == 1 and outcomes[0]["target_id"] == locked.get_instance_id(), "the locked enemy comes before the nearest")
	Input.action_press("move_right")
	await ticks(10)
	check((-player.global_basis.z).dot((locked.global_position - player.global_position).normalized()) > 0.9, "locked: he faces the enemy while he steps aside")
	target.free()
	locked.free()
	await fresh()


func heavy() -> void:
	var target := foe(FAR + Vector3(0, 0, -1.6))
	var damage: Array[float] = []
	for held in [3, 30, 90]:
		await fresh()
		Input.action_press("attack_heavy")
		await ticks(held)
		Input.action_release("attack_heavy")
		await ticks(55)
		check(names() == [&"heavy"], "one heavy blow after %d ticks: %s" % [held, names()])
		if outcomes:
			damage.append(outcomes[0]["damage"])
	check(damage.size() == 3 and damage[0] == 30.0 and damage[1] > 35.0 and absf(damage[2] - 54.0) < 0.01, "holding makes it stronger: %s" % [damage])
	player.set(&"ember_shards", 5)
	player.set(&"leap_level", 3)
	await fresh()
	await tap("attack_light", 1)
	await ticks(20)
	check(outcomes.size() == 1 and absf(outcomes[0]["damage"] - 13.75) < 0.01, "shards and full stature strengthen the gada")
	player.set(&"ember_shards", 0)
	player.set(&"leap_level", 1)
	target.free()


func plunge() -> void:
	var ring: Array[Foe] = [foe(FAR + Vector3(3.5, 0, 0)), foe(FAR + Vector3(0, 0, -3.5)), foe(FAR + Vector3(-5.5, 0, 0))]
	for level in [2, 3]:
		player.set(&"leap_level", level)
		await fresh()
		await tap("jump", 2)
		await ticks(20)
		await tap("attack_heavy", 1)
		await ticks(60)
		if level == 2:
			check(&"ground_shock" not in names(), "no ground shock before level 3")
		else:
			check(names() == [&"ground_shock", &"ground_shock"], "the shock reaches 4 m: %s" % [names()])
			check(ring[2].combatant.health == 1000.0, "and no further")
			check(mine.stamina >= 80.0 and mine.stamina < 100.0, "paid once")
	player.set(&"leap_level", 1)
	for one in ring:
		one.free()


func shoulder() -> void:
	var target := foe(FAR + Vector3(0, 0, -14))
	for able in [false, true]:
		player.set(&"can_charge", able)
		await fresh()
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await ticks(35)
		await tap("attack_light", 1)
		var began := player.global_position.z
		await ticks(3)
		let_go()
		await ticks(45)
		if able:
			check(names() == [&"shoulder_charge"], "the shoulder charge hits: %s" % [names()])
			check(began - player.global_position.z > 4.0, "and carries him forward")
		else:
			check(&"shoulder_charge" not in names(), "no charge before it is learned")
	player.set(&"can_charge", false)
	target.free()


func dodges() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -12))
	await fresh()
	Input.action_press("move_right")
	await tap("dodge", 1)
	await physics_frame
	# The press is read by now. A blow here still meets tick 0 of the dodge.
	check(player.get(&"_state") == &"dodge" and mine.stamina == 82.0, "a dodge costs 18: %s" % mine.stamina)
	Input.action_release("move_right")
	var results: Dictionary[int, StringName] = {}
	var long := 0
	while player.get(&"_state") == &"dodge":
		if long in [1, 2, 14, 15]:
			results[long] = strike(enemy, blow(0.0))
		await physics_frame
		long += 1
	check(results == ({1: &"hit", 2: &"dodged", 14: &"dodged", 15: &"hit"} as Dictionary[int, StringName]), "safe on ticks 2 to 14: %s" % results)
	near(long + 1, 25, 0, "ticks of a dodge")
	check(player.global_position.x > 3.0 and absf(player.global_position.z - 60.0) < 0.2, "rolls the way he moves: %s" % player.global_position)
	# Out of a strike only while it recovers.
	for row: Array in [[4, false], [20, true]]:
		await fresh()
		await tap("attack_light", 1)
		await ticks(row[0])
		await tap("dodge", 1)
		await ticks(2)
		check((player.get(&"_state") == &"dodge") == row[1], "dodge %d ticks into a strike" % row[0])
		await ticks(50)
		check(not executor.call(&"busy") and player.get(&"_state") == &"move" and mine.stamina > 60.0, "nothing is stuck after it")
	await fresh()
	await tap("attack_light", 1)
	await ticks(16)
	await tap("attack_light", 1)
	await tap("dodge", 1)
	await ticks(60)
	check(not executor.call(&"busy") and mine.stamina > 80.0, "a press before the dodge does not strike after it")
	await fresh()
	mine.spend_stamina(90.0)
	await tap("dodge", 1)
	await ticks(3)
	check(player.get(&"_state") == &"move", "no dodge without stamina")
	enemy.free()


## A press is read in the second tick from here, so `ticks(11)` is 9 ticks after it.
func guards() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -2))
	for row: Array in [[2, &"parried"], [11, &"parried"], [12, &"blocked"]]:
		await fresh()
		Input.action_press("guard")
		await ticks(row[0])
		check(strike(enemy, blow(10.0)) == row[1], "guard down for %d ticks: %s" % row)
		check(mine.health == 100.0 and enemy.combatant.is_staggered() == (row[1] == &"parried"), "health and the attacker")
		enemy.combatant.revive()
	await fresh()
	Input.action_press("guard")
	await ticks(20)
	Input.action_press("move_right")
	await ticks(15)
	near(flat_speed(), 2.2, 0.1, "walks behind his guard")
	Input.action_release("move_right")
	await tap("attack_light", 1)
	await ticks(4)
	check(not mine.is_guarding(), "a strike lowers the guard")
	await ticks(31)
	check(strike(enemy, blow(10.0)) == &"blocked", "a guard held since before the strike comes back without a counter")
	await fresh()
	await tap("attack_light", 1)
	await ticks(20)
	Input.action_press("guard")
	await ticks(25)
	check(mine.is_guarding(), "pressed during the recovery and still down: he guards")
	await fresh()
	Input.action_press("guard")
	await ticks(20)
	mine.stagger(0.3)
	await ticks(25)
	check(mine.is_guarding() and strike(enemy, blow(10.0)) == &"blocked", "after a stagger the guard comes back without a counter")
	enemy.free()


func reactions() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -2))
	await fresh()
	strike(enemy, blow(5.0, 5.0, true))
	await ticks(40)
	check(player.global_position.z > 60.8, "a heavy blow pushes him back: %s" % player.global_position)
	check(flat_speed() < 0.01, "and it ends")
	await fresh()
	Input.action_press("attack_heavy")
	await ticks(20)
	strike(enemy, blow(5.0, 100.0))
	await ticks(3)
	check(mine.is_staggered() and player.get(&"_heavy_hold") == -1, "a stagger ends the charge")
	await ticks(60)
	check(outcomes.size() == 1 and not executor.call(&"busy"), "and the button still down does nothing")
	await fresh()
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await ticks(30)
	check(mine.stamina < 98.0, "a sprint near an enemy takes stamina")
	mine.spend_stamina(mine.stamina)
	rig.yaw = PI
	await ticks(20)
	near(flat_speed(), 6.5, 0.1, "out of breath he runs")
	enemy.free()


func focus() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -1.6))
	player.set(&"prana", 3.0)
	for able in [false, true]:
		player.set(&"can_focus", able)
		await fresh()
		strike(enemy, blow(60.0))
		Input.action_press("focus")
		await ticks(50)
		check(mine.health == 40.0, "nothing before the second is over")
		await ticks(15)
		near(mine.health, 85.0 if able else 40.0, 0.01, "healing, learned: %s" % able)
		near(player.get(&"prana"), 2.0 if able else 3.0, 0.01, "prana")
		await ticks(80)
		near(mine.health, 85.0 if able else 40.0, 0.01, "one press heals once")
	await fresh()
	strike(enemy, blow(60.0))
	Input.action_press("focus")
	await ticks(30)
	Input.action_release("focus")
	await ticks(60)
	check(mine.health == 40.0 and player.get(&"prana") == 2.0, "let go early: nothing spent")
	await fresh()
	await tap("focus", 70)
	check(player.get(&"prana") == 2.0, "nothing to heal, nothing spent")
	await tap("attack_light", 1)
	await ticks(33)
	near(player.get(&"prana"), 2.2, 0.001, "a landed hit brings prana back")
	player.set(&"can_focus", false)
	events.emit_signal(&"item_collected", &"ember_shard", 2)
	check(player.get(&"ember_shards") == 2, "counts ember shards")
	strike(enemy, blow(50.0))
	events.emit_signal(&"item_collected", &"lotus", 1)
	check(mine.health == 90.0, "a lotus heals")
	player.set(&"ember_shards", 0)
	enemy.free()


func kneel() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -1.6))
	var said: Array = []
	var kneeling := func() -> void: said.append("kneel")
	var restored := func(id: StringName) -> void: said.append(id)
	events.connect(&"player_kneeling", kneeling)
	events.connect(&"player_restored", restored)
	events.emit_signal(&"checkpoint_reached", &"court", Vector3(20, 0, 20))
	# From the middle of each thing he can be doing, with every button down.
	for doing: Array in [["attack_light", 6], ["attack_heavy", 20], ["jump", 30], ["dodge", 20], ["guard", 25]]:
		await fresh()
		said.clear()
		rig._set_lock(enemy)
		Input.action_press("move_forward")
		Input.action_press(doing[0])
		await ticks(doing[1])
		if doing[0] == "guard":
			strike(enemy, blow(500.0))  # breaks the guard
		strike(enemy, blow(500.0, 100.0, true))
		var what := "kneeling out of %s" % doing[0]
		check(said == ["kneel"] and mine.health == 0.0, what + ": says so once")
		check(rig.lock_target == null and not rig._enabled and not executor.call(&"busy"), what + ": lock and strike are gone")
		await ticks(5)
		var there := player.global_position
		await ticks(100)
		check(player.global_position.distance_to(there) < 0.05 and strike(enemy, blow(500.0)) == &"ignored", what + ": stays and is left alone")
		check(said == ["kneel"], what + ": not back yet")
		Input.action_release("move_forward")
		outcomes.clear()
		await ticks(50)
		check(said == ["kneel", &"court"], what + ": back after 2.5 s: %s" % [said])
		near(player.global_position.distance_to(Vector3(20, 0, 20)), 0.0, 0.1, what + ": at the checkpoint")
		await ticks(20)
		check(mine.health == 100.0 and mine.stamina == 100.0 and rig._enabled, what + ": whole again")
		check(outcomes.is_empty() and player.is_on_floor() and flat_speed() < 0.01 and not mine.is_guarding()
				and player.get(&"_state") == &"move" and player.get(&"_leap_hold") == -1 and player.get(&"_heavy_hold") == -1,
				what + ": the button still down does nothing")
	let_go()
	await ticks(2)
	await tap("attack_light", 1)
	await ticks(3)
	check(executor.call(&"busy"), "and he can fight again")
	# A teleport while he kneels must not leave him on his knees.
	await fresh()
	said.clear()
	strike(enemy, blow(500.0))
	player.call(&"teleport", Vector3(5, 0, 5), 0.0)
	await ticks(155)
	check(said == ["kneel", &"court"] and mine.health == 100.0, "a teleport does not stop the return")
	player.call(&"setup", &"sugriva")
	check(player.get(&"_model").id == &"sugriva" and mine.health == 100.0, "Sugriva")
	await ticks(2)
	await tap("attack_light", 1)
	await ticks(3)
	check(executor.call(&"busy"), "and Sugriva fights")
	player.call(&"setup", &"hanuman")
	events.disconnect(&"player_kneeling", kneeling)
	events.disconnect(&"player_restored", restored)
	enemy.free()


func reach() -> void:
	var said: Array = []
	var see := func(id: StringName, prompt: String) -> void: said.append([id, prompt])
	var lose := func(id: StringName) -> void: said.append(id)
	events.connect(&"interact_focus", see)
	events.connect(&"interact_blur", lose)
	await fresh()
	var things: Array[Thing] = []
	for row: Array in [[&"near", 1.0], [&"far", 1.6]]:
		var thing := Thing.new()
		thing.interact_id = row[0]
		thing.collision_layer = 16
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		thing.add_child(shape)
		thing.add_to_group(&"interactable")
		thing.position = FAR + Vector3(row[1], 0, 0)
		root.add_child(thing)
		things.append(thing)
	await ticks(4)
	check(said[-1] == [&"near", "Look"], "the nearest one: %s" % [said])
	await tap("interact", 5)
	check(things[0].used == 1 and things[1].used == 0, "one press uses it once")
	player.call(&"set_control", false)
	await ticks(2)
	check(said[-1] == &"near", "no prompt without control")
	await tap("interact", 2)
	check(things[0].used == 1, "and no use")
	player.call(&"set_control", true)
	await ticks(3)
	things[0].free()
	await ticks(3)
	check(said[-2] == &"near" and said[-1] == [&"far", "Look"], "the next one when the first is gone: %s" % [said])
	things[1].free()
	await ticks(3)
	check(said[-1] == &"far", "nothing left")
	events.disconnect(&"interact_focus", see)
	events.disconnect(&"interact_blur", lose)


func fight_rates() -> void:
	var ends: Array = []
	for rate in [30, 60, 144]:
		Engine.max_fps = rate
		var target := foe(FAR + Vector3(1.0, 0, -3.0))
		await fresh()
		for action: String in ["attack_light", "attack_light", "dodge", "attack_heavy"]:
			await tap(action, 3)
			await ticks(33)
		await ticks(40)
		ends.append([player.global_position.snappedf(0.001), snappedf(target.combatant.health, 0.01), snappedf(mine.stamina, 0.01),
				outcomes.map(func(row: Dictionary) -> int: return row["tick"])])
		target.free()
	Engine.max_fps = 0
	check(ends[0] == ends[1] and ends[1] == ends[2], "the same fight at 30, 60 and 144 frames: %s" % [ends])
