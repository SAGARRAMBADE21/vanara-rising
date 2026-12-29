extends "res://tests/fixtures/enemies/enemy_test.gd"


func run() -> void:
	await _drop()
	await _shelf()
	await _corner()
	await _wall()
	await _slope()
	await _apart()
	await _navigation()
	finish("enemy_movement")


func _drop() -> void:
	# A plateau 20 m wide, and the target on another one behind a gorge.
	fresh(0.0)
	block(Vector3(0.0, -5.0, 0.0), Vector3(20.0, 10.0, 20.0))
	block(Vector3(0.0, -5.0, -24.0), Vector3(20.0, 10.0, 20.0))
	block(Vector3(0.0, -10.5, 0.0), Vector3(100.0, 1.0, 100.0))
	var foe := enemy(&"shade_wolf", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -16.0))
	var lowest := 0.0
	for i in 60 * 12:
		await physics_frame
		lowest = minf(lowest, foe.position.y)
		if i % 60 == 0:
			strike(hero, foe, 0.0, 0.0, true)
	check(foe.position.z < -7.0, "it runs up to the edge, was at %.1f" % foe.position.z)
	check(lowest > -0.5, "it never goes over a deep drop, lowest %.1f" % lowest)
	hero.position = Vector3(0.0, 0.0, 8.0)
	for i in 60 * 6:
		await physics_frame
		if i % 20 == 0:
			strike(hero, foe, 0.0, 0.0, true)
		lowest = minf(lowest, foe.position.y)
	check(lowest > -0.5, "heavy blows don't throw it over the edge")
	# A step of 2 m is no reason to stop.
	fresh(0.0)
	block(Vector3(0.0, -5.0, 0.0), Vector3(20.0, 10.0, 20.0))
	block(Vector3(0.0, -2.5, 0.0), Vector3(100.0, 1.0, 100.0))
	foe = enemy(&"raider", Vector3(0.0, 0.0, -6.0))
	fighter(Vector3(0.0, -2.0, -18.0))
	check(await until(func() -> bool: return foe.position.y < -1.8, 8.0), "it jumps down 2 m")


## Down a step and over a short shelf, with a deep drop behind it.
func _shelf() -> void:
	for kind: StringName in [&"shade_wolf", &"raider"]:
		for depth: float in [0.5, 1.0, 2.0, 3.0]:
			fresh(0.0)
			block(Vector3(0.0, -5.0, 0.0), Vector3(20.0, 10.0, 20.0))
			block(Vector3(0.0, -2.0, -10.0 - depth * 0.5), Vector3(20.0, 1.0, depth))
			block(Vector3(0.0, -10.5, 0.0), Vector3(100.0, 1.0, 100.0))
			block(Vector3(0.0, -5.0, -25.0), Vector3(20.0, 10.0, 20.0))
			var foe := enemy(kind, Vector3.ZERO)
			var hero := fighter(Vector3(0.0, 0.0, -18.0 if kind == &"raider" else -21.0))
			var lowest := 0.0
			for i in 480:
				await physics_frame
				lowest = minf(lowest, foe.position.y)
				if i > 240 and i % 30 == 0:
					strike(hero, foe, 0.0, 0.0, true)
			check(foe.position.z < -8.0, "%s runs to the edge of a %.1f m shelf" % [kind, depth])
			check(lowest > -2.0, "%s stays on a %.1f m shelf, lowest %.1f" % [kind, depth, lowest])


## A wall leads it along towards an edge.
func _corner() -> void:
	fresh(0.0)
	block(Vector3(0.0, -5.0, 0.0), Vector3(20.0, 10.0, 20.0))
	block(Vector3(0.0, -10.5, 0.0), Vector3(100.0, 1.0, 100.0))
	var wall := block(Vector3(5.0, 1.0, -6.0), Vector3(16.0, 2.0, 0.5))
	wall.rotation.y = 0.5
	var foe := enemy(&"shade_wolf", Vector3(4.0, 0.0, 0.0))
	fighter(Vector3(16.0, 3.0, -9.0))
	var lowest := 0.0
	for i in 60 * 8:
		await physics_frame
		lowest = minf(lowest, foe.position.y)
	check(lowest > -0.5, "a wall doesn't lead it over the edge, lowest %.1f" % lowest)


func _wall() -> void:
	fresh()
	block(Vector3(1.0, 0.6, -6.0), Vector3(8.0, 1.2, 0.6))
	var foe := enemy(&"raider", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -12.0))
	check(await until(func() -> bool: return flat(foe, hero) < 5.0, 12.0), "it finds its way along a wall")


func _slope() -> void:
	fresh()
	var ramp := block(Vector3(0.0, 0.0, -14.0), Vector3(10.0, 1.0, 20.0))
	ramp.rotation.x = deg_to_rad(25.0)
	await ticks(2)
	var foe := enemy(&"raider", Vector3.ZERO)
	foe.set_physics_process(false)
	var height := 0.0
	foe.home = Vector3.ZERO
	foe._at_home = true
	for i in 60 * 5:
		foe._wish = Vector3(0.0, 0.0, -5.0)
		foe._move(1.0 / 60.0)
		height = maxf(height, foe.position.y)
		await physics_frame
	check(height > 3.0, "it climbs a slope of 25 degrees, reached %.1f" % height)


func _apart() -> void:
	fresh()
	var foes: Array = []
	for i in 5:
		foes.append(enemy(&"raider", Vector3(i * 0.3, 0.0, 0.0)))
	foes.append(enemy(&"raider", Vector3.ZERO))
	await ticks(90)
	var least := INF
	for a in foes.size():
		for b in a:
			least = minf(least, flat(foes[a], foes[b]))
	check(least > 1.3, "they spread to 1.4 m, least %.2f" % least)
	var gone: Node3D = foes.pop_back()
	gone.free()
	fighter(Vector3(0.0, 0.0, -9.0))
	least = INF
	for i in 60 * 15:
		await physics_frame
		for a in foes.size():
			for b in a:
				least = minf(least, flat(foes[a], foes[b]))
	check(least > 1.2, "and don't crowd in a fight, least %.2f" % least)


func _navigation() -> void:
	# The straight way is closed by a wall with wings. Only the navigation map knows the way round.
	fresh()
	block(Vector3(0.0, 0.6, -6.0), Vector3(12.0, 1.2, 0.6))
	block(Vector3(-6.0, 0.6, -2.0), Vector3(0.6, 1.2, 8.0))
	block(Vector3(6.0, 0.6, -2.0), Vector3(0.6, 1.2, 8.0))
	var mesh := NavigationMesh.new()
	mesh.vertices = PackedVector3Array([
		Vector3(-5, 0, 6), Vector3(5, 0, 6), Vector3(5, 0, -5), Vector3(-5, 0, -5),
		Vector3(12, 0, 6), Vector3(12, 0, 3), Vector3(5, 0, 3), Vector3(7, 0, 3),
		Vector3(12, 0, -14), Vector3(7, 0, -14), Vector3(7, 0, -7), Vector3(-5, 0, -7), Vector3(-5, 0, -14)])
	mesh.add_polygon(PackedInt32Array([0, 1, 6, 2, 3]))
	mesh.add_polygon(PackedInt32Array([1, 4, 5, 7, 6]))
	mesh.add_polygon(PackedInt32Array([7, 5, 8, 9, 10]))
	mesh.add_polygon(PackedInt32Array([10, 9, 12, 11]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = mesh
	world.add_child(region)
	await ticks(10)
	var foe := enemy(&"raider", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -12.0))
	check(await until(func() -> bool: return flat(foe, hero) < 5.0, 15.0), "it follows the navigation map")
	check(not foe._path.is_empty(), "the map was used")
