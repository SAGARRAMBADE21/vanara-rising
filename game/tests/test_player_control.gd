extends "res://tests/test_player_fight.gd"
## What is left of a move when control goes or he is teleported, and what a button does that is old, early or late.


func groups() -> void:
	mine = player.call(&"get_combatant")
	executor = player.get(&"_executor")
	events.connect(&"combat_outcome", func(outcome: Dictionary) -> void: outcomes.append(outcome))
	await control_goes()
	await control_returns()
	await teleports()
	await counter_window()
	await shock()
	await charge_after_roll()
	await focus_length()
	await hidden_cliff()


func control_goes() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -2))
	await fresh()
	await tap("attack_light", 2)
	await ticks(4)
	player.call(&"set_control", false)
	await check_stopped("strike")

	await fresh()
	await tap("dodge", 2)
	await ticks(3)
	check(player.get(&"_state") == &"dodge", "rolls")
	player.call(&"set_control", false)
	await check_stopped("roll")

	await fresh()
	await tap("jump", 55)
	await ticks(8)
	check(player.get(&"_leaping") and rig.fov > rig.BASE_FOV, "leaps")
	player.call(&"set_control", false)
	await check_stopped("leap")

	player.set(&"leap_level", 3)
	for wait in [1, 7]:
		await fresh()
		await tap("jump", 2)
		await ticks(18)
		await tap("attack_heavy", 2)
		await ticks(wait)
		check(player.get(&"_state") == &"plunge", "plunges")
		player.call(&"set_control", false)
		await check_stopped("plunge after %d" % wait)
	player.set(&"leap_level", 1)
	check(enemy.combatant.health == 1000.0, "the enemy is unharmed")
	enemy.free()

	var cliff := box(Vector3(12, 16, 6), Vector3(0, 8, -8), 64)
	await place(Vector3(0, 0, -4.4))
	Input.action_press("move_forward")
	await ticks(50)
	player.call(&"set_control", false)
	await ticks(2)
	var there := player.global_position
	await ticks(30)
	check(player.get(&"_state") == &"climb" and player.global_position.distance_to(there) < 0.02 and there.y > 0.5, "on a wall he holds on")
	player.call(&"set_control", true)
	cliff.free()


func check_stopped(what: String) -> void:
	var from := player.global_position
	var top := from.y
	for i in 45:
		await physics_frame
		top = maxf(top, player.global_position.y)
	var way := player.global_position - from
	check(Vector2(way.x, way.z).length() < 0.01, "without control the %s goes no further: %s" % [what, way])
	check(top < from.y + 0.01 and player.is_on_floor(), "the %s: he falls and lands" % what)
	check(outcomes.is_empty() and mine.immune, "the %s hits nobody: %s" % [what, names()])
	check(player.get(&"_state") == &"move" and not executor.call(&"busy"), "the %s is over" % what)
	near(rig.fov, rig.BASE_FOV, 0.01, "field of view after the %s" % what)
	player.call(&"set_control", true)


func control_returns() -> void:
	# Pressed in the same moment, or a little later: both are new.
	for wait in [0, 1, 2]:
		await fresh()
		player.call(&"set_control", false)
		await ticks(3)
		player.call(&"set_control", true)
		await ticks(wait)
		await tap("attack_light", 3)
		check(executor.call(&"busy"), "a press %d ticks after control is back counts" % wait)
	var enemy := foe(FAR + Vector3(0, 0, -12))
	player.set(&"can_focus", true)
	for button in ["jump", "dodge", "attack_light", "attack_heavy", "guard", "focus"]:
		await fresh()
		strike(enemy, blow(20.0))
		player.call(&"set_control", false)
		await ticks(3)
		Input.action_press(button)
		await ticks(3)
		player.call(&"set_control", true)
		await ticks(4)
		check(player.get(&"_state") == &"move" and not executor.call(&"busy") and not mine.is_guarding() and player.is_on_floor()
				and player.get(&"_leap_hold") == -1 and player.get(&"_heavy_hold") == -1, "%s still down does nothing" % button)
		Input.action_release(button)
		await ticks(12)
		check(player.is_on_floor() and not executor.call(&"busy"), "nor does letting go of %s" % button)
	player.set(&"can_focus", false)
	enemy.free()
	await fresh()
	player.call(&"set_control", false)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(5)
	near(flat_speed(), 0.0, 0.01, "no control, no speed")
	player.call(&"set_control", true)
	await ticks(14)
	near(flat_speed(), 11.0, 0.05, "movement and sprint go on")


func teleports() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -2))
	for button in ["dodge", "guard"]:
		await fresh()
		await tap(button, 2)
		await ticks(3)
		player.call(&"teleport", FAR, 0.0)
		await ticks(1)
		check(strike(enemy, blow(5.0)) == &"hit", "%s does not outlast a teleport" % button)
		enemy.combatant.revive()
	enemy.free()


func counter_window() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -2))
	# A light strike lasts 33 ticks. Pressed at its end, he is struck when the press is 9 or 10 ticks old.
	for row: Array in [[6, &"parried"], [9, &"parried"], [10, &"hit"]]:
		await fresh()
		await tap("attack_light", 1)
		await ticks(28)
		await tap("guard", 2)
		while player.get(&"_age")[&"guard"] < row[0]:
			await physics_frame
		check(not executor.call(&"busy"), "the strike is over")
		check(strike(enemy, blow(5.0)) == row[1], "a tap late in a strike, struck after %d ticks: %s" % row)
		enemy.combatant.revive()
	await fresh()
	await tap("attack_light", 1)
	await ticks(5)
	Input.action_press("guard")
	await ticks(31)
	check(not executor.call(&"busy") and mine.is_guarding(), "a guard held through the strike comes back")
	check(strike(enemy, blow(5.0)) == &"blocked", "without a counter")
	Input.action_release("guard")
	await ticks(3)
	Input.action_press("guard")
	await ticks(3)
	check(strike(enemy, blow(5.0)) == &"parried", "a new press brings a new one")
	enemy.free()


## 4 m around the body, wherever the hand is.
func shock() -> void:
	var left := foe(FAR + Vector3(-3.95, 0, 0))
	var right := foe(FAR + Vector3(4.8, 0, 0))
	var ahead := foe(FAR + Vector3(0, 0, -2))
	var model: Node = player.get(&"_model")
	var before: Skeleton3D = model.skeleton
	var bones := Skeleton3D.new()
	bones.add_bone("hand.R")
	bones.set_bone_pose_position(0, Vector3(0.7, 1.2, -0.4))
	model.add_child(bones)
	player.set(&"leap_level", 3)
	for with: Skeleton3D in [before, bones]:
		await fresh()
		model.skeleton = with
		rig._set_lock(ahead)
		await tap("jump", 2)
		await ticks(20)
		await tap("attack_heavy", 2)
		await ticks(50)
		check(left.combatant.health < 1000.0, "the shock reaches 3.95 m to the left, skeleton %s" % with)
		check(right.combatant.health == 1000.0, "but not 4.8 m to the right, skeleton %s" % with)
		left.combatant.revive()
		right.combatant.revive()
	player.set(&"leap_level", 1)
	model.skeleton = before
	bones.free()
	left.free()
	right.free()
	ahead.free()


func charge_after_roll() -> void:
	player.set(&"can_charge", true)
	for still in [false, true]:
		await fresh()
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await ticks(16)
		await tap("dodge", 2)
		if not still:
			let_go()
		await ticks(17)
		await tap("attack_light", 1)
		await ticks(9)
		check(executor.call(&"busy") and executor.get(&"_def").id == &"light_1", "a roll out of a sprint ends in no charge")
	player.set(&"can_charge", false)


func focus_length() -> void:
	var enemy := foe(FAR + Vector3(0, 0, -12))
	player.set(&"can_focus", true)
	player.set(&"prana", 3.0)
	await fresh()
	strike(enemy, blow(60.0))
	Input.action_press("focus")
	var seen := 1  # The tick that heals has left the state already.
	for i in 70:
		await physics_frame
		if player.get(&"_state") == &"focus":
			seen += 1
	check(seen == 60 and mine.health > 80.0, "focus takes 60 ticks, not %d" % seen)
	player.set(&"can_focus", false)
	enemy.free()


func hidden_cliff() -> void:
	var cliff := box(Vector3(12, 16, 6), Vector3(0, 8, -8), 64)
	for row: Array in [[-4.85, &"move"], [-4.99, &"climb"]]:
		# The front of the plain wall: 25 cm before the cliff, then nearly level with it.
		var plain := box(Vector3(12, 16, 0.2 if row[1] == &"move" else 0.02), Vector3(0, 8, row[0]))
		await place(Vector3(0, 0, -4.0))
		Input.action_press("move_forward")
		await ticks(50)
		check(player.get(&"_state") == row[1], "an ordinary wall at %.2f before a cliff: %s" % [row[0], player.get(&"_state")])
		plain.free()
	cliff.free()
	let_go()
