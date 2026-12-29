class_name WorldGrass
extends Node3D
## Grass that follows the eye: thick tufts near by, simpler and wider ones further out, weeds and seed stalks between them.
## Each ring is cut into tiles, so that only what the camera sees is drawn.

var _rings: Array[Node3D] = []
var _steps: Array[float] = []


func build(terrain: WorldTerrain) -> void:
	match Settings.get_value("quality"):
		"low":
			_ring(terrain, "grass", _tuft(12, 3, 0.50, 1.7), 0.50, 0.0, 18.0, 6.0)
		"medium":
			_ring(terrain, "grass", _tuft(20, 4, 0.32, 1.0), 0.32, 0.0, 8.0, 3.2)
			_ring(terrain, "grass", _tuft(12, 3, 0.55, 1.8), 0.55, 7.0, 24.0, 8.8)
			_ring(terrain, "grass", _tuft(10, 2, 1.20, 3.6), 1.20, 22.0, 52.0, 19.2)
			_ring(terrain, "weeds", _weed(), 0.90, 0.0, 16.0, 7.2)
		_:
			_ring(terrain, "grass", _tuft(26, 4, 0.30, 0.9), 0.30, 0.0, 9.0, 3.0)
			_ring(terrain, "grass", _tuft(15, 3, 0.50, 1.6), 0.50, 8.0, 28.0, 8.0)
			_ring(terrain, "grass", _tuft(12, 2, 1.10, 3.2), 1.10, 26.0, 76.0, 22.0)
			_ring(terrain, "weeds", _weed(), 0.75, 0.0, 22.0, 7.5)


func _ring(terrain: WorldTerrain, shader: String, mesh: Mesh, cell: float, from: float, to: float, tile: float) -> void:
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shaders/%s.gdshader" % shader)
	for key: String in ["height_map", "normal_map", "ground_map", "noise_map"]:
		material.set_shader_parameter(key, terrain.material.get_shader_parameter(key))
	material.set_shader_parameter("pictures", load("res://textures/grass.webp"))
	material.set_shader_parameter("cell", cell)
	material.set_shader_parameter("from", from)
	material.set_shader_parameter("to", to)
	var tiles := {}
	var side := int(ceil(to / cell)) + 1
	for z in range(-side, side + 1):
		for x in range(-side, side + 1):
			var d := Vector2(x, z).length() * cell
			if d < to + cell and d > from - 3.0 - 1.5 * cell:
				var key := Vector2i(floori(x * cell / tile), floori(z * cell / tile))
				if not tiles.has(key):
					tiles[key] = PackedFloat32Array()
				var list: PackedFloat32Array = tiles[key]
				list.append_array([1.0, 0.0, 0.0, x * cell, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, z * cell])
				tiles[key] = list
	var ring := Node3D.new()
	for key: Vector2i in tiles:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = tiles[key].size() / 12
		multi.buffer = tiles[key]
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = material
		node.custom_aabb = AABB(Vector3(key.x * tile - 1.0, -500.0, key.y * tile - 1.0), Vector3(tile + 2.0, 1100.0, tile + 2.0))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(node)
	add_child(ring)
	_rings.append(ring)
	_steps.append(cell)


## One tuft of curved blades. Colour: red, green = foot in the tuft, blue = chance of its own.
func _tuft(blades: int, joints: int, cell: float, wider: float) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := 0
	for b in blades:
		var turn := b * 2.39996 + random.randf_range(-0.5, 0.5)
		var far := sqrt((b + 0.5) / blades)
		var foot := Vector2(cos(turn), sin(turn)) * far * random.randf_range(0.6, 1.0) * 0.5
		var heading := turn + random.randf_range(-1.1, 1.1)
		var way := Vector3(cos(heading), 0.0, sin(heading))
		var side := Vector3(-way.z, 0.0, way.x)
		var tall := random.randf_range(0.16, 0.50) * (1.15 - 0.35 * far)
		var bend := random.randf_range(0.15, 0.55) * tall * (0.5 + 0.8 * far)
		var curl := random.randf_range(0.0, 0.35) * tall
		var wide := random.randf_range(0.0022, 0.0042) * wider
		var base := Vector3(foot.x, 0.0, foot.y) * 2.0 * cell * 0.75
		var mark := Color(foot.x + 0.5, foot.y + 0.5, random.randf())
		for j in joints + 1:
			var t := float(j) / joints
			var p := base + way * (bend * t + curl * t * t * t) + Vector3.UP * (tall * t - curl * 0.9 * t * t * t)
			var w := wide * (0.55 + 1.2 * t - 1.75 * t * t) * 1.35 if t > 0.0 else wide * 0.7
			var up := (way * -tall + Vector3.UP * (bend + curl * 3.0 * t * t)).normalized()
			for s: float in ([-1.0, 1.0] if j < joints else [0.0]):
				st.set_color(mark)
				st.set_uv(Vector2(s * 0.5 + 0.5, t))
				st.set_normal((up + side * s * 0.55).normalized())
				st.add_vertex(p + side * s * w)
		for j in joints:
			var k := at + j * 2
			for i: int in ([k, k + 1, k + 2, k + 1, k + 3, k + 2] if j < joints - 1 else [k, k + 1, k + 2]):
				st.add_index(i)
		at += joints * 2 + 1
	return st.commit()


## Two bent cards that cross.
func _weed() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in 2:
		var side := Vector3.RIGHT.rotated(Vector3.UP, c * 1.45)
		var way := side.cross(Vector3.UP)
		for j in 3:
			for s: float in [-0.5, 0.5]:
				st.set_uv(Vector2(s + 0.5, j * 0.5))
				st.set_normal((way + Vector3.UP * 0.4 + side * s).normalized())
				st.add_vertex(side * s + Vector3.UP * j * 0.5 + way * 0.16 * j * j * 0.25 * (1.0 if c == 0 else -1.0))
		for j in 2:
			var k := c * 6 + j * 2
			for i: int in [k, k + 1, k + 2, k + 1, k + 3, k + 2]:
				st.add_index(i)
	return st.commit()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	for i in _rings.size():
		var step := _steps[i]
		_rings[i].global_position = Vector3(snappedf(camera.global_position.x, step), 0.0, snappedf(camera.global_position.z, step))
