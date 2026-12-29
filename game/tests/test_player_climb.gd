extends "res://tests/test_player_move.gd"
## Climbing, checkpoints, control and what is saved.


func groups() -> void:
	await climbs()
	await places()


func climbs() -> void:
	var state := func() -> StringName: return player.get(&"_state")
	for tilt in [0.0, -20.0, 15.0]:
		var wall := box(Vector3(12, 16, 6), Vector3(0, 0, -8), 64, deg_to_rad(tilt))
		await place(Vector3(0, 0, -1.0 if tilt >= 0.0 else -0.5))
		Input.action_press("move_forward")
		await ticks(60)
		check(state.call() == &"climb", "pushing against a cliff of %d degrees climbs it: %s %s" % [tilt, state.call(), player.global_position])
		check(player.global_position.y > 0.6, "and goes up")
		var before := player.global_position
		Input.action_release("move_forward")
		await ticks(40)
		check(state.call() == &"climb" and player.global_position.distance_to(before) < 0.12,
				"he hangs still at %d degrees, moved %.2f" % [tilt, player.global_position.distance_to(before)])
		Input.action_press("move_right")
		await ticks(30)
		Input.action_release("move_right")
		check(player.global_position.x > before.x + 1.0 and state.call() == &"climb", "moves to the side")
		Input.action_press("move_forward")
		for i in 400:
			await physics_frame
			if state.call() == &"move":
				break
		await ticks(5)
		check(player.global_position.y > 7.0 and player.is_on_floor(), "over the top edge at %d degrees: %s" % [tilt, player.global_position])
		check(player.call(&"get_combatant").stamina == 100.0, "climbing is free")
		wall.free()

	var cliff := box(Vector3(12, 16, 6), Vector3(0, 8, -8), 64)
	# From the air, then off again.
	await place(Vector3(0, 0, -4.4))
	await tap("jump", 2)
	await ticks(12)
	check(state.call() == &"climb", "clings when he jumps at the wall")
	Input.action_press("jump")
	await ticks(12)
	Input.action_release("jump")
	check(state.call() == &"move" and player.velocity.z > 4.0, "jump pushes off: %s" % player.velocity)
	var highest := player.global_position.y
	await ticks(60)
	check(player.is_on_floor() and highest > 1.0, "and he lands")
	# Down to the ground and away.
	await place(Vector3(0, 0, -4.4))
	Input.action_press("move_forward")
	await ticks(50)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await ticks(80)
	check(state.call() == &"move" and player.is_on_floor() and player.global_position.z > -3.5, "climbs down and walks away")
	# The side edge holds him.
	await place(Vector3(5, 0, -4.4))
	Input.action_press("move_forward")
	await ticks(40)
	Input.action_release("move_forward")
	Input.action_press("move_right")
	await ticks(60)
	check(state.call() == &"climb" and player.global_position.x < 6.0, "does not slip off the side")
	cliff.free()
	await ticks(3)
	check(state.call() == &"move", "falls when the wall is gone")
	# Rough rock from a mesh, as the real cliffs are.
	var rock := rough_cliff()
	await place(Vector3(0, 0, -3.0))
	Input.action_press("move_forward")
	for i in 500:
		await physics_frame
		if player.global_position.y > 9.0 and player.is_on_floor():
			break
	check(player.global_position.y > 9.0, "climbs rough rock to the top: %s %s" % [state.call(), player.global_position])
	rock.free()
	# An ordinary wall is not for climbing.
	var plain := box(Vector3(12, 16, 6), Vector3(0, 8, -8))
	await place(Vector3(0, 0, -4.4))
	Input.action_press("move_forward")
	await ticks(30)
	check(state.call() == &"move" and player.is_on_floor(), "layer 1 alone is no climbing wall")
	plain.free()
	let_go()


## Ten metres high with bumps of 0.3 m, and a flat top.
func rough_cliff() -> StaticBody3D:
	var random := RandomNumberGenerator.new()
	random.seed = 3
	var grid: Array[PackedVector3Array] = []
	for row in 12:
		var line := PackedVector3Array()
		for column in 13:
			var bump := random.randf_range(-0.15, 0.15) if row < 10 else 0.0
			line.append(Vector3(column - 6.0, minf(row, 10.0), -5.0 + bump - (8.0 if row == 11 else 0.0)))
		grid.append(line)
	var faces := PackedVector3Array()
	for row in 11:
		for column in 12:
			var corners := [grid[row][column], grid[row][column + 1], grid[row + 1][column + 1], grid[row + 1][column]]
			for corner: int in [0, 2, 1, 0, 3, 2]:
				faces.append(corners[corner])
	var body := box(Vector3.ONE, Vector3.ZERO, 64)
	var mesh := ConcavePolygonShape3D.new()
	mesh.set_faces(faces)
	(body.get_child(0) as CollisionShape3D).shape = mesh
	return body


func places() -> void:
	await place(Vector3(3, 0, 3), 1.0)
	near(player.rotation.y, 1.0, 0.001, "teleport turns him")
	near(rig.yaw, 1.0, 0.001, "and the camera")
	events.emit_signal(&"checkpoint_reached", &"courtyard", Vector3(10, 0, 10))
	# Off the edge of the floor, which ends at 200.
	await place(Vector3(0, 0, 197), PI)
	var combatant: Node = player.call(&"get_combatant")
	Input.action_press("move_forward")
	var lowest := 0.0
	for i in 400:
		await physics_frame
		lowest = minf(lowest, player.global_position.y)
		if lowest < -50.0 and player.global_position.y > -1.0:
			break
	let_go()
	await ticks(3)
	near(lowest, -120.0, 1.0, "falls as far as the void")
	near(player.global_position.distance_to(Vector3(10, 0, 10)), 0.0, 0.1, "below the world: back at the checkpoint")
	check(combatant.health == 100.0, "without harm")

	var cave := box(Vector3(20, 1, 20), Vector3(900, -300.5, 0))
	await place(Vector3(900, -300, 0))
	await ticks(20)
	near(player.global_position.y, -300.0, 0.05, "the cave at -300 is no void")
	await place(Vector3(10, 0, 10))
	cave.free()

	player.call(&"set_control", false)
	check(not rig._enabled and combatant.immune, "no control: camera off, nothing hurts")
	Input.action_press("move_forward")
	await tap("jump", 3)
	await ticks(10)
	check(player.velocity.length() < 0.1, "no control, no movement")
	Input.action_press("jump")
	await ticks(2)
	player.call(&"set_control", true)
	await ticks(10)
	Input.action_release("jump")
	await ticks(3)
	check(player.is_on_floor() and flat_speed() > 6.0 and rig._enabled, "control back: he runs, the old press does not make him jump")
	await tap("jump", 2)
	await ticks(3)
	check(not player.is_on_floor(), "a new press does")
	let_go()

	# The menu closes on the button that also jumps.
	await place(Vector3.ZERO)
	Input.action_press("jump")
	await ticks(20)
	paused = true
	Input.action_release("jump")
	await ticks(3)
	Input.action_press("jump")
	paused = false
	await ticks(3)
	Input.action_release("jump")
	await ticks(5)
	check(player.is_on_floor(), "no jump out of the pause menu")

	player.set(&"leap_level", 2)
	player.set(&"can_focus", true)
	player.set(&"ember_shards", 7)
	var kept: Variant = JSON.parse_string(JSON.stringify(player.call(&"snapshot")))
	player.set(&"leap_level", 1)
	player.set(&"can_focus", false)
	player.set(&"ember_shards", 0)
	check(player.call(&"restore", kept), "restores what went through JSON")
	check(player.get(&"leap_level") == 2 and player.get(&"can_focus") and not player.get(&"can_charge") and player.get(&"ember_shards") == 7, "all of it")
	for bad: Variant in [null, {}, {"leap_level": 5, "can_focus": true, "can_charge": true, "ember_shards": 1},
			{"leap_level": 1, "can_focus": 1, "can_charge": true, "ember_shards": 1},
			{"leap_level": 1, "can_focus": true, "can_charge": true, "ember_shards": "many"}]:
		check(not player.call(&"restore", bad), "refuses %s" % [bad])
	check(player.get(&"leap_level") == 2 and player.get(&"ember_shards") == 7, "and keeps what was there")
	player.set(&"leap_level", 1)
