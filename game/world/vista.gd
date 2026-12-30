class_name Vista
extends Node3D
## The ranges, forests and headlands beyond the playable world. Seen from afar only, so it has no collision.

const PARTS := 8


func _ready() -> void:
	var raw := FileAccess.get_file_as_bytes("res://world/terrain/vista.bin.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var rings := raw.decode_s32(0)
	var around := raw.decode_s32(4)
	var numbers := raw.slice(8).to_float32_array()
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shaders/vista.gdshader")
	material.set_shader_parameter("colour", load("res://world/terrain/vista.webp"))
	material.set_shader_parameter("shape", load("res://world/terrain/vista_shape.webp"))
	material.set_shader_parameter("noise_map", load("res://textures/noise.webp"))
	var wide := around / PARTS
	for part in PARTS:
		var points := PackedVector3Array()
		var index := PackedInt32Array()
		for r in rings:
			for i in wide + 1:
				var at := (r * around + (part * wide + i) % around) * 3
				points.append(Vector3(numbers[at], numbers[at + 1], numbers[at + 2]))
		for r in rings - 1:
			for i in wide:
				var a := r * (wide + 1) + i
				var b := a + wide + 1
				index.append_array([a, a + 1, b, a + 1, b + 1, b])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_INDEX] = index
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(node)
