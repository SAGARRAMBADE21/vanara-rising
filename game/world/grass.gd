class_name WorldGrass
extends Node3D
## Grass that follows the eye: a thick ring near by, a thin one further out.

var _rings: Array[MultiMeshInstance3D] = []
var _steps: Array[float] = []


func build(terrain: WorldTerrain) -> void:
	var quality: String = Settings.get_value("quality")
	if quality == "low":
		_ring(terrain, 0.62, 0.0, 16.0, 9, 1.25)
		return
	_ring(terrain, 0.42, 0.0, 24.0, 13, 1.0)
	_ring(terrain, 0.95, 20.0, 72.0 if quality != "medium" else 50.0, 11, 2.3)


func _ring(terrain: WorldTerrain, cell: float, from: float, to: float, blades: int, wider: float) -> void:
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shaders/grass.gdshader")
	for key: String in ["height_map", "normal_map", "ground_map", "noise_map"]:
		material.set_shader_parameter(key, terrain.material.get_shader_parameter(key))
	material.set_shader_parameter("cell", cell)
	material.set_shader_parameter("from", from)
	material.set_shader_parameter("to", to)
	material.set_shader_parameter("width_more", wider)
	var spots := PackedFloat32Array()
	var side := int(ceil(to / cell))
	for z in range(-side, side + 1):
		for x in range(-side, side + 1):
			var d := Vector2(x, z).length() * cell
			if d < to + cell and d > from - 4.0 * cell - 1.0:
				spots.append_array([1.0, 0.0, 0.0, x * cell, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, z * cell])
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _clump(blades, 4 if from == 0.0 else 2, cell)
	multi.instance_count = spots.size() / 12
	multi.buffer = spots
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.custom_aabb = AABB(Vector3(-to, -500.0, -to), Vector3(to * 2.0, 1100.0, to * 2.0))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_rings.append(node)
	_steps.append(cell)


func _clump(blades: int, joints: int, cell: float) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := 0
	for b in blades:
		var turn := random.randf() * TAU
		var way := Vector3(cos(turn), 0.0, sin(turn))
		var side := Vector3(-way.z, 0.0, way.x)
		var foot := Vector3(random.randf_range(-0.5, 0.5), 0.0, random.randf_range(-0.5, 0.5)) * cell * 1.15
		var tall := random.randf_range(0.22, 0.52)
		var bend := random.randf_range(0.10, 0.75) * tall
		var wide := random.randf_range(0.0055, 0.0095)
		for j in joints + 1:
			var t := float(j) / joints
			var p := foot + way * bend * t * t + Vector3.UP * tall * (t - 0.18 * t * t * bend / tall)
			var w := wide * (1.0 - pow(t, 2.2))
			var normal := (Vector3.UP * bend * t * 1.6 + way * -1.0 * (1.0 - t * 0.3) * tall).normalized() * -1.0
			for s: float in ([-1.0, 1.0] if j < joints else [0.0]):
				st.set_uv(Vector2(s * 0.5 + 0.5, t))
				st.set_normal((normal + side * s * 0.5).normalized())
				st.add_vertex(p + side * s * w)
		for j in joints:
			var k := at + j * 2
			for i: int in ([k, k + 1, k + 2, k + 1, k + 3, k + 2] if j < joints - 1 else [k, k + 1, k + 2]):
				st.add_index(i)
		at += joints * 2 + 1
	return st.commit()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	for i in _rings.size():
		var step := _steps[i]
		_rings[i].global_position = Vector3(snappedf(camera.global_position.x, step), 0.0, snappedf(camera.global_position.z, step))
