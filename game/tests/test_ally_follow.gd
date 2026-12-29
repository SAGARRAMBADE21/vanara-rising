extends SceneTree
## Allies walk with the player: over rough ground for 90 s, out of the way, by leaps from afar, to a post.

const SIDE := 129
const TIMES := 6  # faster than life, with the same length of a tick

var checks := 0
var failed := 0
var noise := FastNoiseLite.new()
var player: Walker


class Walker extends CharacterBody3D:
	var height: Callable
	var step := Callable()

	func _init() -> void:
		add_to_group(&"player")
		collision_layer = 2
		collision_mask = 9  # also the allies, the hardest case for "never blocks"
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		shape.shape.height = 2.0
		shape.shape.radius = 0.42
		shape.position.y = 1.0
		add_child(shape)

	func _physics_process(delta: float) -> void:
		if step.is_valid():
			step.call(delta)


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failed += 1
		print("FAIL ", what)


func seconds(time: float) -> void:
	for i in roundi(time * 60.0):
		await physics_frame


func rough(x: float, z: float) -> float:
	return noise.get_noise_2d(x, z) * 9.0 + noise.get_noise_2d(x * 9.0 + 300.0, z * 9.0) * 0.5


func flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


func ground(height: Callable) -> StaticBody3D:
	var data := PackedFloat32Array()
	for j in SIDE:
		for i in SIDE:
			data.append(height.call(i - SIDE / 2, j - SIDE / 2))
	var shape := CollisionShape3D.new()
	shape.shape = HeightMapShape3D.new()
	shape.shape.map_width = SIDE
	shape.shape.map_depth = SIDE
	shape.shape.map_data = data
	var body := StaticBody3D.new()
	body.add_child(shape)
	root.add_child(body)
	return body


func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	var body := StaticBody3D.new()
	body.position = at
	body.add_child(shape)
	root.add_child(body)
	return body


func ally(kind: StringName, at: Vector3) -> Node3D:
	var made: Node3D = load("res://actors/allies/ally.tscn").instantiate()
	made.kind = kind
	made.position = at
	root.add_child(made)
	return made


func route(way: float) -> Vector3:
	var turn := way / 26.0
	var x := sin(turn) * 38.0
	var z := sin(turn * 2.0) * 26.0
	return Vector3(x, rough(x, z), z)


func _initialize() -> void:
	await process_frame
	Engine.physics_ticks_per_second = 60 * TIMES
	Engine.max_physics_steps_per_frame = 60
	Engine.time_scale = TIMES
	noise.seed = 4
	noise.frequency = 0.02
	player = Walker.new()
	root.add_child(player)
	await rough_ground()
	await out_of_the_way()
	await from_afar()
	await post()
	await every_kind()
	player.free()
	await process_frame
	if failed == 0:
		print("OK ally_follow ", checks)
	quit(1 if failed else 0)


func rough_ground() -> void:
	var land := ground(rough)
	var things: Array[Node] = [land]
	var random := RandomNumberGenerator.new()
	random.seed = 11
	while things.size() < 60:
		var x := random.randf_range(-50, 50)
		var z := random.randf_range(-40, 40)
		var free := true
		for i in 200:
			free = free and flat(route(i * 0.85) - Vector3(x, 0, z)) > 2.2
		if free:
			var high := random.randf_range(0.5, 2.4)
			things.append(box(Vector3(x, rough(x, z) + high * 0.3, z), Vector3(random.randf_range(0.8, 3.0), high, random.randf_range(0.8, 3.0))))
	player.position = route(0.0)
	var squad: Array[Node3D] = []
	var kinds: Array[StringName] = [&"angada", &"jambavan", &"vanara_a", &"vanara_b", &"vanara_c", &"vanara_a"]
	for i in kinds.size():
		var at := route(-3.0 - i)
		squad.append(ally(kinds[i], at + Vector3.UP * 0.2))
	var way := [0.0, 0.0]  # how far, how long
	player.step = func(delta: float) -> void:
		way[1] += delta
		var pace: float = [2.2, 6.5, 6.5, 0.0, 11.0, 6.5][int(way[1] / 5.0) % 6]
		way[0] += pace * delta
		player.global_position = route(way[0])
	var alone: Array[float] = [0, 0, 0, 0, 0, 0]
	var longest := 0.0
	var farthest := 0.0
	var jumps := 0
	var under := 0
	var last: Array[Vector3] = []
	for one in squad:
		last.append(one.position)
	for tick in 90 * 60:
		await physics_frame
		for i in squad.size():
			var here := squad[i].global_position
			var gap := here.distance_to(player.global_position)
			alone[i] = alone[i] + 1.0 / 60.0 if gap > 14.0 else 0.0
			longest = maxf(longest, alone[i])
			farthest = maxf(farthest, gap)
			jumps += int(here.distance_to(last[i]) > 1.5)
			under += int(here.y < rough(here.x, here.z) - 0.6)
			last[i] = here
	print("  90 s: farthest %.1f m, longest beyond 14 m %.1f s, put back %d times" % [farthest, longest, jumps])
	check(longest < 4.0, "nobody stays behind, %.1f s" % longest)
	check(farthest < 40.0, "nobody is lost, %.1f m" % farthest)
	check(jumps == 0, "nobody had to be put back, %d" % jumps)
	check(under == 0, "nobody sinks into the ground, %d" % under)
	player.step = Callable()
	await seconds(6.0)
	for one in squad:
		var gap := flat(one.global_position - player.global_position)
		check(gap > 2.0 and gap < 8.0, "%s waits 3 to 7 m away, %.1f" % [one.kind, gap])
		for other in squad:
			check(one == other or flat(one.global_position - other.global_position) > 0.9, "%s and %s stand apart" % [one.kind, other.kind])
	for node in squad + things as Array:
		node.queue_free()
	await seconds(0.1)


func flat_ground() -> StaticBody3D:
	return box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))


func out_of_the_way() -> void:
	var land := flat_ground()
	player.position = Vector3.ZERO
	var one := ally(&"vanara_a", Vector3(1.9, 0.1, 2.8))
	await seconds(1.0)
	var rest := one.global_position
	# Straight at the ally, walking and sprinting: the player keeps the whole speed.
	for pace: float in [2.2, 6.5, 11.0]:
		one.hold(rest, 0.0)
		player.global_position = rest + Vector3(0, 0, 6)
		one.global_position = rest
		await seconds(0.5)
		var nearest := [INF]
		player.step = func(_delta: float) -> void:
			player.velocity = Vector3(0, 0, -pace)
			player.move_and_slide()
			nearest[0] = minf(nearest[0], flat(one.global_position - player.global_position))
		var from := player.global_position.z
		await seconds(9.0 / pace)
		player.step = Callable()
		var went := from - player.global_position.z
		check(absf(went - 9.0) < 0.4, "at %.1f m/s the player is not slowed: %.2f of 9 m" % [pace, went])
		if pace < 7.0:
			check(nearest[0] > 0.6, "at %.1f m/s the ally steps aside: %.2f m" % [pace, nearest[0]])
	# The player stops very close.
	one.global_position = rest
	player.global_position = rest + Vector3(0.6, 0, 0)
	await seconds(1.0)
	check(flat(one.global_position - player.global_position) >= 0.88, "makes room for a player who stands close, %.2f" % flat(one.global_position - player.global_position))
	one.queue_free()
	land.queue_free()
	await seconds(0.1)


func from_afar() -> void:
	var land := flat_ground()
	var wall := box(Vector3(0, 1.5, -20), Vector3(60, 3, 1))
	player.global_position = Vector3(0, 0, 0)
	var one := ally(&"angada", Vector3(0, 0.1, -38))
	var highest := 0.0
	var time := 0.0
	while time < 5.0 and one.global_position.distance_to(player.global_position) > 9.0:
		await physics_frame
		time += 1.0 / 60.0
		highest = maxf(highest, one.global_position.y)
	check(highest > 3.0, "leaps over the wall, %.1f m high" % highest)
	check(time < 4.0, "and is back after %.1f s" % time)
	player.global_position = Vector3(150, 0, 100)
	await seconds(2.0)
	check(flat(one.global_position - player.global_position) < 8.5, "a player who travelled far finds the ally there")
	# A ledge three metres up, too high to walk.
	var ledge := box(Vector3(150, 1.8, 60), Vector3(24, 3.6, 24))
	player.global_position = Vector3(150, 3.6, 60)
	await seconds(9.0)
	check(one.global_position.y > 3.0, "follows onto a ledge, y %.1f" % one.global_position.y)
	for node: Node in [one, land, wall, ledge]:
		node.queue_free()
	await seconds(0.1)


func post() -> void:
	var land := flat_ground()
	player.global_position = Vector3.ZERO
	var one := ally(&"nila", Vector3(3, 0.1, 3))
	one.hold(Vector3(12, 0, -5), PI * 0.5)
	await seconds(5.0)
	player.global_position = Vector3(-40, 0, 0)
	await seconds(2.0)
	check(flat(one.global_position - Vector3(12, 0, -5)) < 1.0, "goes to the post and stays when the player leaves")
	check(absf(angle_difference(one.rotation.y, PI * 0.5)) < 0.1, "and looks the way it was told")
	check(one.state == 1, "the state is HOLD")
	one.follow()
	await seconds(6.0)
	check(flat(one.global_position - player.global_position) < 8.0, "follows again")
	one.queue_free()
	land.queue_free()
	await seconds(0.1)


func every_kind() -> void:
	var land := flat_ground()
	player.global_position = Vector3.ZERO
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/allies.json"))
	for kind: StringName in [&"sugriva", &"angada", &"jambavan", &"nila", &"nala", &"vanara_a", &"vanara_b", &"vanara_c", &"bear"]:
		check(data.kinds.has(String(kind)), "%s is in the data" % kind)
		var one := ally(kind, Vector3(2, 0.1, 3))
		await seconds(0.1)
		var combatant: Combatant = one.get_combatant()
		check(one.collision_layer == 8 and one.is_in_group(&"combatant") and combatant.team == &"vanara", "%s is an ally" % kind)
		check(combatant.health == data.kinds[String(kind)].health, "%s has its own health" % kind)
		one.queue_free()
		await seconds(0.05)
	check(data.kinds.angada.speed > data.kinds.jambavan.speed and data.kinds.jambavan.health > data.kinds.angada.health, "Angada is fast, Jambavan strong")
	land.queue_free()
