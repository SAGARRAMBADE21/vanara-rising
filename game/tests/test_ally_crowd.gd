extends SceneTree

var checks := 0
var failures := 0
var eye := Camera3D.new()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _hill(x: float, z: float) -> float:
	return 3.0 * sin(x * 0.12) + 2.0 * cos(z * 0.09)


func _at(crowd: Node3D, i: int) -> Vector3:
	return crowd._figures.multimesh.get_instance_transform(i).origin


func _act(crowd: Node3D, i: int) -> int:
	return int(crowd._buffer[i * 20 + 16]) % 4


func _all_act(crowd: Node3D, act: int) -> bool:
	for i in crowd._yaw.size():
		if _act(crowd, i) != act:
			return false
	return true


func _initialize() -> void:
	await process_frame
	var script: GDScript = load("res://actors/allies/crowd.gd")
	root.add_child(eye)
	eye.make_current()
	eye.position = Vector3(0, 5, 30)
	var crowd: Node3D = script.new()
	crowd.set_process(false)
	crowd.height_at = _hill
	root.add_child(crowd)
	_check(crowd.is_in_group(&"hidden_in_cinematics"), "hidden in cinematics")
	_check(not crowd.is_in_group(&"combatant"), "takes no part in fights")

	var center := Vector3(4, 0, -3)
	crowd.fill(center, 20.0, 400, [&"vanara_a", "vanara_b", &"vanara_c"])
	_check(crowd.get_child_count() == 1 and crowd._figures.multimesh.instance_count == 400, "one node for all")
	var before: Array[Vector3] = []
	var close := INF
	var grounded := true
	var inside := true
	var sizes := {}
	var furs := {}
	for i in 400:
		var here := _at(crowd, i)
		inside = inside and Vector2(here.x - center.x, here.z - center.z).length() <= 20.01
		grounded = grounded and absf(here.y - _hill(here.x, here.z)) < 0.01
		for other in before:
			close = minf(close, here.distance_to(other))
		before.append(here)
		sizes[snappedf(crowd._size[i], 0.01)] = true
		furs[crowd._figures.multimesh.get_instance_color(i).to_html()] = true
	_check(inside, "within the radius")
	_check(grounded, "on the ground")
	_check(close > 0.6, "not inside each other: %.2f m" % close)
	_check(sizes.size() > 10 and furs.size() > 50, "they differ")
	_check(crowd._figures.global_transform == Transform3D.IDENTITY, "in world space")

	crowd.sit()
	_check(_all_act(crowd, 1), "sit")
	crowd.cheer()
	_check(_all_act(crowd, 2), "cheer")
	_check(int(crowd._buffer[16]) == 2 + 4 * 1, "the shader knows what they did before")

	# The run: over the ground, never deep under it, in their places at the end.
	var goal := Vector3(44, 0, -33)
	crowd.run_to(goal)
	var worst := 0.0
	var slowest := INF
	var fastest := 0.0
	var ran := 0
	for frame in 1200:
		var was: Vector3 = Vector3(crowd._buffer[3], crowd._buffer[7], crowd._buffer[11])
		crowd._process(1.0 / 60.0)
		var is_at := Vector3(crowd._buffer[3], crowd._buffer[7], crowd._buffer[11])
		var pace := Vector2(is_at.x - was.x, is_at.z - was.z).length() * 60.0
		if _act(crowd, 0) == 3 and crowd._runners.has(0) and frame > 60:
			slowest = minf(slowest, pace)
			fastest = maxf(fastest, pace)
		for i in range(0, 400, 7):
			worst = maxf(worst, absf(crowd._buffer[i * 20 + 7] - _hill(crowd._buffer[i * 20 + 3], crowd._buffer[i * 20 + 11])))
		ran = frame
		if crowd._runners.is_empty():
			break
	_check(ran < 800, "everybody arrives: %d frames" % ran)
	_check(worst < 0.15, "they follow the ground: %.2f m off" % worst)
	_check(slowest > 4.5 and fastest < 7.5, "at an even pace: %.1f to %.1f" % [slowest, fastest])
	var placed := true
	for i in 400:
		var here := _at(crowd, i)
		var there := before[i] + goal - center
		placed = placed and Vector2(here.x - there.x, here.z - there.z).length() < 0.05 and absf(here.y - _hill(here.x, here.z)) < 0.01
	_check(placed, "in their places around the point")
	_check(_all_act(crowd, 0), "and they stand")
	var facing: Vector3 = -crowd._figures.multimesh.get_instance_transform(0).basis.z.normalized()
	_check(facing.dot(Vector3(40, 0, -30).normalized()) > 0.98, "looking where they ran")

	# Called away in the middle: the places still hold.
	crowd.run_to(center)
	for frame in 150:
		crowd._process(1.0 / 60.0)
	crowd.run_to(goal)
	var jump := 0.0
	for frame in 1200:
		var was: float = crowd._buffer[3]
		crowd._process(1.0 / 60.0)
		jump = maxf(jump, absf(crowd._buffer[3] - was))
	_check(jump < 0.2, "no jump when called away")
	_check(Vector2(_at(crowd, 5).x - before[5].x - 40.0, _at(crowd, 5).z - before[5].z + 30.0).length() < 0.05, "back in their places")
	crowd.run_to(center)
	for frame in 100:
		crowd._process(1.0 / 60.0)
	crowd.sit()
	var stopped := _at(crowd, 9)
	crowd._process(1.0 / 60.0)
	_check(_all_act(crowd, 1) and _at(crowd, 9) == stopped and absf(stopped.y - _hill(stopped.x, stopped.z)) < 0.01, "sit ends a run")

	# Far away.
	crowd.run_to(goal)
	eye.position = goal + Vector3(0, 0, 160)
	crowd._process(1.0 / 60.0)
	var clock: float = crowd._now
	_check(crowd._runners.is_empty() and crowd._figures.visible, "beyond 120 m the run is over")
	_check(Vector2(_at(crowd, 5).x - goal.x, _at(crowd, 5).z - goal.z).length() < 20.0 + 45.0, "near the point")
	crowd._process(1.0 / 60.0)
	_check(crowd._now == clock, "and nothing moves")
	eye.position = goal + Vector3(0, 0, 260)
	crowd._process(1.0 / 60.0)
	_check(not crowd._figures.visible, "beyond 220 m they are gone")
	eye.position = goal + Vector3(0, 5, 30)
	crowd._process(1.0 / 60.0)
	_check(crowd._figures.visible and crowd._now > clock, "and there again")

	# Time: 400 running on the slope.
	var best := INF
	for tried in 4:
		crowd.fill(center, 20.0, 400, [&"vanara_a"])
		crowd.run_to(goal)
		for frame in 60:
			crowd._process(1.0 / 60.0)
		var times: Array[int] = []
		for frame in 200:
			var start := Time.get_ticks_usec()
			crowd._process(1.0 / 60.0)
			times.append(Time.get_ticks_usec() - start)
		times.sort()
		best = minf(best, times[100])
		if best < 1000.0:
			break
	print("400 running figures: %d us a frame" % best)
	_check(best < 1000.0, "under 1 ms of script a frame")

	# Own looks, no kinds, no ground.
	var box := BoxMesh.new()
	var own := Shader.new()
	own.code = "shader_type spatial; uniform float now;"
	crowd.mesh = box
	crowd.shader = own
	crowd.height_at = Callable()
	crowd.fill(Vector3(0, 7, 0), 5.0, 12, [])
	_check(crowd._figures.multimesh.mesh == box and crowd.material.shader == own, "mesh and shader from outside")
	_check(_at(crowd, 3).y == 7.0, "flat without a height function")
	crowd.fill(Vector3.ZERO, 5.0, 0, [])
	_check(crowd.get_child_count() == 0, "nobody")
	crowd.fill(Vector3.ZERO, 5.0, 30, [&"bear"])
	crowd.clear()
	_check(crowd.get_child_count() == 0 and crowd._buffer.is_empty(), "nothing left after clear()")
	crowd.run_to(goal)
	crowd.cheer()
	crowd._process(1.0 / 60.0)
	_check(crowd.get_child_count() == 0, "an empty crowd does nothing")
	crowd.free()

	if failures == 0:
		print("OK ally_crowd ", checks)
	quit(1 if failures else 0)
