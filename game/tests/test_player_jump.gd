extends "res://tests/test_player_move.gd"
## Jump height, coyote time, buffer and the reach of the great leap, at three frame rates.


func groups() -> void:
	await jumps()
	await leaps()
	await rates()


func jumps() -> void:
	await place(Vector3.ZERO)
	charges.clear()
	var tapped: Array = await jump(3)
	near(tapped[1], 2.2, 0.1, "height of a jump")
	check(tapped[0] < 0.05, "a jump on the spot stays there")
	check(tapped[2] < 55, "no floating: %d ticks" % tapped[2])
	check(charges.is_empty(), "a tap shows no charge")

	# Coyote time: 6 ticks. The first tick in the air has passed when the loop ends, and a press here is read one tick later.
	var ledge := box(Vector3(6, 4, 6), Vector3(0, 2, 0))
	for row: Array in [[2, true], [6, true], [7, false]]:
		await place(Vector3(0, 4, 0))
		Input.action_press("move_forward")
		while player.is_on_floor():
			await physics_frame
		await ticks(maxi(row[0] - 2, 0))
		Input.action_press("jump")
		await ticks(3)
		check((player.velocity.y > 0.0) == row[1], "jump read in tick %d after the edge: %.1f" % [row[0], player.velocity.y])
	# Held over the edge: he jumps by himself, the press is not lost.
	await place(Vector3(0, 4, -2.5))
	Input.action_press("jump")
	Input.action_press("move_forward")
	var rose := false
	for i in 40:
		await physics_frame
		rose = rose or player.velocity.y > 5.0
	check(rose, "jump held over the edge still jumps")
	ledge.free()

	# The buffer: pressed in the air shortly before the ground.
	for row: Array in [[5, true], [14, false]]:
		await place(Vector3.ZERO)
		var air: int = tapped[2]
		await tap("jump", 2)
		await ticks(air - row[0])
		await tap("jump", 1)
		var again := false
		for i in 25:
			await physics_frame
			again = again or player.velocity.y > 5.0
		check(again == row[1], "jump pressed %d ticks before the ground: %s" % [row[0], again])
	let_go()


func leaps() -> void:
	var wanted := [18.0, 30.0, 55.0]
	for level in [1, 2, 3]:
		player.set(&"leap_level", level)
		for steer in [false, true]:
			await place(Vector3(0, 0, 60))
			rig.yaw = 0.3
			charges.clear()
			if steer:
				player.velocity = Vector3.ZERO
			Input.action_press("jump")
			await ticks(70)
			var from := player.global_position
			if steer:
				Input.action_press("move_forward")
			Input.action_release("jump")
			await ticks(4)
			check(rig._fast, "the camera hears of the leap")
			while not player.is_on_floor():
				await physics_frame
			var way := player.global_position - from
			near(Vector2(way.x, way.z).length(), wanted[level - 1], 1.2, "leap at level %d, steering %s" % [level, steer])
			near(atan2(-way.x, -way.z), 0.3, 0.02, "along the camera")
			check(charges.max() == 1.0 and charges[-1] == 0.0, "charge goes to 1 and back to 0")
	player.set(&"leap_level", 1)
	rig.yaw = 0.0
	var last := 0.0
	for held in [12, 25, 40, 56]:
		await place(Vector3(0, 0, 60))
		var row: Array = await jump(held)
		check(row[0] > last + 1.0, "longer charge, longer leap: %d ticks %.1f m" % [held, row[0]])
		last = row[0]
	player.set(&"leap_level", 9)
	check(player.get(&"leap_level") == 3, "level stays within 1 to 3")
	player.set(&"leap_level", 1)


## The same presses on the same ticks have to end in the same place.
func rates() -> void:
	var ends: Array[Vector3] = []
	for rate in [30, 60, 144]:
		Engine.max_fps = rate
		await place(Vector3(0, 0, 50))
		Input.action_press("move_forward")
		await ticks(20)
		Input.action_press("sprint")
		await ticks(20)
		await tap("jump", 4)
		await ticks(60)
		Input.action_press("jump")
		await ticks(40)
		Input.action_release("jump")
		Input.action_press("move_right")
		await ticks(90)
		let_go()
		await ticks(30)
		ends.append(player.global_position.snappedf(0.001))
	Engine.max_fps = 0
	check(ends[0] == ends[1] and ends[1] == ends[2], "the same at 30, 60 and 144 frames: %s" % [ends])
