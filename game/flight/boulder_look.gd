extends MultiMeshInstance3D
## Stand-in: rough rocks, the whole pool in one draw call, and the shards of the last one that broke.

const GONE := Basis(Vector3.RIGHT * 0.001, Vector3.UP * 0.001, Vector3.BACK * 0.001)

var _shards := CPUParticles3D.new()


func build(count: int) -> void:
	var rock := _rock()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = rock
	multimesh.instance_count = count
	for i in count:
		hide_stone(i)
	_shards.name = "Shards"
	_shards.emitting = false
	_shards.one_shot = true
	_shards.explosiveness = 1.0
	_shards.amount = 14
	_shards.lifetime = 1.2
	_shards.mesh = rock
	_shards.spread = 180.0
	_shards.initial_velocity_min = 8.0
	_shards.initial_velocity_max = 22.0
	_shards.angular_velocity_max = 300.0
	_shards.scale_amount_min = 0.15
	_shards.scale_amount_max = 0.6
	add_child(_shards)


## Puts a stone somewhere new, without a streak from its last place.
func start_stone(i: int, at: Vector3, radius: float) -> void:
	show_stone(i, at, Basis.IDENTITY, radius)
	multimesh.reset_instance_physics_interpolation(i)


func show_stone(i: int, at: Vector3, turn: Basis, radius: float) -> void:
	multimesh.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * radius), at))


func hide_stone(i: int) -> void:
	multimesh.set_instance_transform(i, Transform3D(GONE, multimesh.get_instance_transform(i).origin))


func burst(i: int, at: Vector3) -> void:
	hide_stone(i)
	_shards.position = at
	_shards.reset_physics_interpolation()
	_shards.restart()


func _rock() -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 20
	ball.rings = 12
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.7
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		# Never wider than the radius the logic counts with.
		points[i] *= clampf(0.88 + noise.get_noise_3dv(points[i]) * 0.5, 0.65, 1.0)
	arrays[Mesh.ARRAY_VERTEX] = points
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.23, 0.21, 0.2)
	stone.roughness = 1.0
	tool.set_material(stone)
	return tool.commit()
