extends SceneTree

const TICK := 1.0 / 60.0

var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _shore(x: float, _z: float) -> float:
	return x * 0.1  # the lake is where x < 0


func _run(flock: Node3D, seconds: float) -> void:
	for tick in int(seconds * 60.0):
		flock._process(TICK)


func _initialize() -> void:
	await process_frame
	seed(7)
	var script: GDScript = load("res://actors/animals/flock.gd")
	var player := Node3D.new()
	player.add_to_group(&"player")
	player.position = Vector3(60, 0, 0)
	root.add_child(player)
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.make_current()
	eye.position = Vector3(40, 10, 0)

	for kind: StringName in [&"egret", &"goose"]:
		var flock: Node3D = script.new()
		flock.kind = kind
		flock.height_at = _shore
		flock.position = Vector3(0, 0.5, 0)
		flock.circle_center = Vector3(-20, 0, 0)
		player.position = Vector3(60, 0, 0)
		flock.set_process(false)
		root.add_child(flock)
		flock.set_process(false)
		_check(flock._birds.multimesh.instance_count == 60 and flock.get_child_count() == 1, "one node for 60 birds")
		_run(flock, 5.0)
		_check(flock.flying() == 0, "calm while nobody is near")
		player.position = Vector3(18, 0, 0)
		_run(flock, 3.0)
		var up := 0
		for i in 60:
			up += int(flock._at[i].y > 1.5)
		_check(flock.flying() == 60 and up == 60, "%s: all take off: %d" % [kind, up])
		var ring: Vector3 = flock.position + flock.circle_center
		var turned := 0.0
		var close := 0
		var far := 0.0
		var low := INF
		var fast := 0.0
		var angle: float = atan2(flock._at[0].z - ring.z, flock._at[0].x - ring.x)
		_run(flock, 6.0)
		for tick in 60 * 20:
			flock._process(TICK)
			var now: float = atan2(flock._at[0].z - ring.z, flock._at[0].x - ring.x)
			turned += angle_difference(angle, now)
			angle = now
			if tick % 60 == 0:
				for i in 60:
					var here: Vector3 = flock._at[i]
					far = maxf(far, Vector2(here.x - ring.x, here.z - ring.z).length())
					low = minf(low, here.y)
					fast = maxf(fast, flock._velocity[i].length())
					for j in i:
						close += int(here.distance_to(flock._at[j]) < 0.5)
		_check(absf(turned) > TAU, "circles over the lake: %.1f turns" % (turned / TAU))
		_check(far < 60.0 and low > 4.0, "stays over it: %.0f m out, %.1f m high" % [far, low])
		_check(fast < 20.0, "at a bird's speed: %.1f" % fast)
		_check(close < 60, "apart from each other: %d" % close)
		_check(flock.flying() == 60, "up as long as the player stands there")
		player.position = Vector3(60, 0, 0)
		var drop := 0.0
		for tick in 60 * 60:
			var was: Vector3 = flock._at[3]
			flock._process(TICK)
			drop = maxf(drop, was.distance_to(flock._at[3]))
		_check(flock.flying() == 0, "all land again, %d still up" % flock.flying())
		_check(drop < 0.4, "without a jump: %.2f" % drop)
		var stand := true
		for i in 60:
			var here: Vector3 = flock._at[i]
			stand = stand and is_equal_approx(here.y, maxf(0.5, _shore(here.x, 0))) and Vector2(here.x, here.z).length() < 17.0
		_check(stand, "on the shore or on the water")

		# Up again in the middle of a landing.
		player.position = Vector3(16, 0, 0)
		_run(flock, 4.0)
		player.position = Vector3(60, 0, 0)
		for tick in 60 * 40:
			flock._process(TICK)
			if flock.flying() < 50:
				break
		player.position = Vector3(10, 0, 0)
		_run(flock, 4.0)
		_check(flock.flying() == 60 and not flock._state.has(2), "a landing is given up")

		# Far away.
		eye.position = Vector3(0, 0, 180)
		flock._process(TICK)
		_check(flock.flying() == 0 and flock._birds.visible, "beyond 120 m they are down")
		var clock: float = flock._now
		flock._process(TICK)
		_check(flock._now == clock, "and nothing moves")
		eye.position = Vector3(0, 0, 260)
		flock._process(TICK)
		_check(not flock._birds.visible, "beyond 220 m they are gone")
		eye.position = Vector3(40, 10, 0)

		var best := INF
		_run(flock, 4.0)
		for tried in 4:
			var times: Array[int] = []
			for tick in 200:
				var start := Time.get_ticks_usec()
				flock._process(TICK)
				times.append(Time.get_ticks_usec() - start)
			times.sort()
			best = minf(best, times[100])
			if best < 1000.0:
				break
		print("60 flying birds: %d us a frame" % best)
		_check(flock.flying() == 60 and best < 1000.0, "under 1 ms of script a frame")
		flock.clear()
		_check(flock.get_child_count() == 0 and flock._buffer.is_empty(), "nothing left after clear()")
		flock._process(TICK)
		flock.free()

	if failures == 0:
		print("OK animal_flock ", checks)
	quit(1 if failures else 0)
