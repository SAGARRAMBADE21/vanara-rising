extends SceneTree
## The player on real ground: speeds, slopes, steps. The other player tests extend this one and bring their own groups.

var player: CharacterBody3D
var rig: Node3D
var events: Node
var checks := 0
var failed := 0
var charges: Array[float] = []


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failed += 1
		print("FAIL ", what)


func near(value: float, wanted: float, off: float, what: String) -> void:
	check(absf(value - wanted) <= off, "%s: wanted %.2f, got %.2f" % [what, wanted, value])


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func let_go() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint", "dodge", "guard", "attack_light", "attack_heavy", "focus"]:
		Input.action_release(action)


func tap(action: String, count := 1) -> void:
	Input.action_press(action)
	await ticks(count)
	Input.action_release(action)


func box(size: Vector3, at: Vector3, layer := 1, tilt := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	body.rotation.x = tilt
	root.add_child(body)
	return body


func place(at: Vector3, yaw := 0.0) -> void:
	let_go()
	await ticks(2)
	player.call(&"teleport", at, yaw)
	await ticks(6)


func flat_speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


## Holds jump, lets go, and gives [flat distance, height, ticks in the air].
func jump(held: int) -> Array:
	var from := player.global_position
	Input.action_press("jump")
	await ticks(held)
	Input.action_release("jump")
	var top := 0.0
	var air := 0
	for i in 400:
		await physics_frame
		top = maxf(top, player.global_position.y - from.y)
		if not player.is_on_floor():
			air += 1
		elif air > 0:
			break
	var way := player.global_position - from
	return [Vector2(way.x, way.z).length(), top, air]


func _initialize() -> void:
	await process_frame
	events = root.get_node("Events")
	events.connect(&"player_leap_charge", func(amount: float) -> void: charges.append(amount))
	box(Vector3(400, 1, 400), Vector3(0, -0.5, 0))
	player = (load("res://actors/player/player.tscn") as PackedScene).instantiate()
	rig = player.get_node(^"CameraRig")
	root.add_child(player)
	await ticks(5)
	await groups()
	let_go()
	# A sound that still plays when the engine ends is reported as a leak.
	for voice in root.get_node("Sound").get_children():
		voice.call(&"stop")
	await create_timer(0.2).timeout
	if failed == 0:
		print("OK %s %d" % [get_script().resource_path.get_file().get_basename().trim_prefix("test_"), checks])
	quit(1 if failed else 0)


func groups() -> void:
	await speeds()
	await ground()


func speeds() -> void:
	check(player.is_in_group(&"player") and player.is_in_group(&"combatant") and player.is_in_group(&"saved"), "groups")
	check(player.collision_layer == 2, "layer 2")
	await place(Vector3.ZERO)
	Input.action_press("move_forward")
	await ticks(12)
	near(flat_speed(), 6.5, 0.05, "run within 12 ticks")
	check(player.velocity.z < -6.0, "forward is where the camera looks")
	Input.action_press("sprint")
	await ticks(12)
	near(flat_speed(), 11.0, 0.05, "sprint")
	check(rig._fast, "the camera hears of the sprint")
	await ticks(60)
	check(player.call(&"get_combatant").stamina == 100.0, "a sprint outside a fight is free")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await ticks(12)
	near(flat_speed(), 0.0, 0.01, "stops within 12 ticks")
	Input.action_press("move_forward", 0.5)
	await ticks(12)
	near(flat_speed(), 2.2, 0.05, "walk with half a stick")
	Input.action_release("move_forward")
	rig.yaw = PI / 2.0
	Input.action_press("move_forward")
	await ticks(30)
	check(player.velocity.x < -6.0, "forward follows the camera")
	near(wrapf(player.rotation.y - PI / 2.0, -PI, PI), 0.0, 0.05, "he turns the way he runs")
	rig.yaw = 0.0
	let_go()


func ground() -> void:
	# Slopes: 48 degrees is ground, 56 is not.
	for row: Array in [[48.0, true], [56.0, false]]:
		var slope := box(Vector3(10, 1, 30), Vector3(0, 0, -20), 1, deg_to_rad(row[0]))
		await place(Vector3(0, 0, -15))
		Input.action_press("move_forward")
		await ticks(110)
		check((player.global_position.y > 5.0) == row[1], "slope of %d degrees, came to %.1f m" % [row[0], player.global_position.y])
		slope.free()
	for height in [0.2, 0.4, 0.55]:
		for speed in [0.5, 1.0]:
			for side in ["", "move_right"]:
				var step := box(Vector3(60, height, 20), Vector3(0, height / 2.0, -14))
				await place(Vector3(0, 0, -3.3))
				Input.action_press("move_forward", speed)
				if side:
					Input.action_press(side, speed)
				await ticks(50 if speed == 1.0 else 75)
				var up: bool = player.global_position.y > height - 0.05
				check(up == (height <= 0.4), "step of %.2f at %.1f %s: %.2f" % [height, speed, side, player.global_position.y])
				step.free()
	var stairs: Array[Node] = []
	for i in 8:
		stairs.append(box(Vector3(6, 0.3 * (i + 1), 0.6 if i < 7 else 12.0), Vector3(0, 0.15 * (i + 1), -4.0 - 0.6 * i - (0.0 if i < 7 else 5.7))))
	await place(Vector3(0, 0, -2))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(55)
	near(player.global_position.y, 2.4, 0.05, "up a staircase")
	for one in stairs:
		one.free()
	# Down the same steps without leaving the ground.
	var high := box(Vector3(6, 0.4, 4), Vector3(0, 0.2, 0))
	await place(Vector3(0, 0.4, 0))
	Input.action_press("move_forward")
	await ticks(40)
	near(player.global_position.y, 0.0, 0.03, "down a step")
	high.free()
	let_go()
