class_name WorldTerrain
extends Node3D
## The land: height data, chunk meshes with four levels of detail, and collision.

const DIR := "res://world/terrain/"
const CHUNK := 64
const TILE := 128
const NEAR := 32  # metres of fine ground to each side of the eye
const LODS := [[64, 0.0, 170.0], [32, 170.0, 360.0], [16, 360.0, 760.0], [8, 760.0, 0.0]]  # quads, from, to

var info: Dictionary
var size := 2048
var samples := 2049
var heights: PackedFloat32Array
var material: ShaderMaterial

var _near: MeshInstance3D


func build() -> void:
	info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "world.json"))
	size = int(info.size)
	samples = int(info.samples)
	var packed := FileAccess.get_file_as_bytes(DIR + "height.bin.gz")
	var raw := packed.decompress(samples * samples * 4, FileAccess.COMPRESSION_GZIP)
	heights = raw.to_float32_array()
	material = ShaderMaterial.new()
	material.shader = load("res://world/shaders/terrain.gdshader")
	material.set_shader_parameter("height_map", ImageTexture.create_from_image(Image.create_from_data(samples, samples, false, Image.FORMAT_RF, raw)))
	material.set_shader_parameter("normal_map", load(DIR + "normal.png"))
	material.set_shader_parameter("ground_map", load(DIR + "ground.png"))
	material.set_shader_parameter("colours", load("res://textures/ground_colour.webp"))
	material.set_shader_parameter("details", load("res://textures/ground_detail.jpg"))
	material.set_shader_parameter("noise_map", load("res://textures/noise.webp"))
	if Settings.get_value("quality") != "low":
		_near_ground()
	_chunks()
	_collision()


func height_at(x: float, z: float) -> float:
	var fx := clampf(x + size * 0.5, 0.0, size - 0.001)
	var fz := clampf(z + size * 0.5, 0.0, size - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	fx -= ix
	fz -= iz
	var i := iz * samples + ix
	return lerpf(lerpf(heights[i], heights[i + 1], fx), lerpf(heights[i + samples], heights[i + samples + 1], fx), fz)


func normal_at(x: float, z: float) -> Vector3:
	return Vector3(height_at(x - 1.0, z) - height_at(x + 1.0, z), 2.0, height_at(x, z - 1.0) - height_at(x, z + 1.0)).normalized()


func place(id: String) -> Vector3:
	var p: Array = info.places[id]
	return Vector3(p[0], height_at(p[0], p[2]), p[2])


## The ground around the eye, fine enough for pebbles and roots to stand out of it.
func _near_ground() -> void:
	material.set_shader_parameter("near_reach", float(NEAR))
	_near = MeshInstance3D.new()
	_near.mesh = _rings([[0.0, 8.0, 0.0625], [8.0, 16.0, 0.125], [16.0, float(NEAR), 0.25]])
	var look: ShaderMaterial = material.duplicate()
	look.set_shader_parameter("fine", true)
	_near.material_override = look
	_near.custom_aabb = AABB(Vector3(-NEAR, -600.0, -NEAR), Vector3(NEAR * 2.0, 1300.0, NEAR * 2.0))
	add_child(_near)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if _near and camera:
		_near.global_position = Vector3(roundf(camera.global_position.x), 0.0, roundf(camera.global_position.z))


## Square rings from, to, step. The outer edge of each has a skirt, marked in red.
func _rings(rings: Array) -> ArrayMesh:
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	for ring: Array in rings:
		var step: float = ring[2]
		var quads := int(ring[1] * 2.0 / step)
		var side := quads + 3
		var first := points.size()
		for j in side:
			for i in side:
				points.append(Vector3(clampi(i - 1, 0, quads) * step - ring[1], 0.0, clampi(j - 1, 0, quads) * step - ring[1]))
				colours.append(Color(1.0 if i == 0 or j == 0 or i == side - 1 or j == side - 1 else 0.0, 0.0, 0.0))
		for j in side - 1:
			for i in side - 1:
				var a := first + j * side + i
				var middle := (points[a] + points[a + side + 1]) * 0.5
				if maxf(absf(middle.x), absf(middle.z)) > ring[0]:
					index.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	return _mesh(points, colours, index)


func _chunks() -> void:
	var meshes: Array[ArrayMesh] = []
	for lod: Array in LODS:
		meshes.append(_grid(lod[0]))
	var count := size / CHUNK
	for cz in count:
		for cx in count:
			var origin := Vector3(cx * CHUNK - size * 0.5, 0.0, cz * CHUNK - size * 0.5)
			var low := INF
			var high := -INF
			for j in range(0, CHUNK + 1, 8):
				for i in range(0, CHUNK + 1, 8):
					var h := heights[(cz * CHUNK + j) * samples + cx * CHUNK + i]
					low = minf(low, h)
					high = maxf(high, h)
			var box := AABB(Vector3(0.0, low - 12.0, 0.0), Vector3(CHUNK, high - low + 24.0, CHUNK))
			for l in LODS.size():
				var node := MeshInstance3D.new()
				node.mesh = meshes[l]
				node.material_override = material
				node.position = origin
				node.custom_aabb = box
				node.visibility_range_begin = LODS[l][1]
				node.visibility_range_end = LODS[l][2]
				if l == LODS.size() - 1:
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)


## A flat grid with a skirt (marked in red) that hides the seams between levels.
func _grid(quads: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	var step := float(CHUNK) / quads
	var side := quads + 3
	for j in side:
		for i in side:
			var skirt := i == 0 or j == 0 or i == side - 1 or j == side - 1
			points.append(Vector3(clampi(i - 1, 0, quads) * step, 0.0, clampi(j - 1, 0, quads) * step))
			colours.append(Color(1.0 if skirt else 0.0, 0.0, 0.0))
	for j in side - 1:
		for i in side - 1:
			var a := j * side + i
			index.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	return _mesh(points, colours, index)


func _mesh(points: PackedVector3Array, colours: PackedColorArray, index: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "ground")
	add_child(body)
	var count := size / TILE
	for tz in count:
		for tx in count:
			var data := PackedFloat32Array()
			for j in TILE + 1:
				var from := (tz * TILE + j) * samples + tx * TILE
				data.append_array(heights.slice(from, from + TILE + 1))
			var shape := HeightMapShape3D.new()
			shape.map_width = TILE + 1
			shape.map_depth = TILE + 1
			shape.map_data = data
			var node := CollisionShape3D.new()
			node.shape = shape
			node.position = Vector3((tx + 0.5) * TILE - size * 0.5, 0.0, (tz + 0.5) * TILE - size * 0.5)
			body.add_child(node)
