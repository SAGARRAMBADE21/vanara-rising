extends "res://cinematics/effects/effect.gd"
## One bolt from the cloud to the ground, with branches, drawn as thin strips that face the camera.

const BOLT := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float strength = 1.0;
void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float core = smoothstep(0.72, 0.9, across);
	ALBEDO = mix(vec3(0.42, 0.52, 1.0), vec3(1.0), core) * (0.6 + core * 4.0);
	ALPHA = clamp((core + across * across * 0.18) * COLOR.a * strength, 0.0, 1.0);
}
"""

var _material: ShaderMaterial
var _sky: DirectionalLight3D
var _dice := RandomNumberGenerator.new()


func _begin() -> void:
	_dice.seed = hash(from)
	_material = _shaded(BOLT)
	var eye := _eye()
	var width := maxf(eye.distance_to((from + to) * 0.5) * 0.011, 0.2)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := _path(from, to, 6)
	_strip(tool, path, width, 1.0, eye)
	for i in 5:
		var at := _dice.randi_range(8, path.size() - 16)
		var down := (to - from) * _dice.randf_range(0.12, 0.28)
		var aside := (to - from).cross(eye - from).normalized() * down.length() * _dice.randf_range(0.5, 1.1) * (1.0 if i % 2 else -1.0)
		_strip(tool, _path(path[at], path[at] + down + aside, 4), width * 0.45, 0.6, eye)
	_add(tool.commit(), _material)
	if not Settings.get_value("reduced_flash"):
		_sky = DirectionalLight3D.new()
		_sky.light_color = Color(0.74, 0.82, 1.0)
		add_child(_sky)
		_sky.look_at_from_position(from, from + Vector3(eye.x - from.x, -absf(from.y - eye.y) - 1.0, eye.z - from.z))


func _show(part: float) -> void:
	var strength := 0.0
	if _sky:
		# Three strokes run down the same path.
		for stroke: Array in [[0.0, 1.0], [0.22, 0.55], [0.4, 0.85]]:
			if part >= stroke[0]:
				strength = maxf(strength, stroke[1] * exp(-(part - stroke[0]) * 9.0))
		_sky.light_energy = strength * 1.3
	else:
		strength = 0.4 * _swell(part, 0.3, 0.4)
	_material.set_shader_parameter("strength", strength)


func _path(a: Vector3, b: Vector3, times: int) -> PackedVector3Array:
	var path := PackedVector3Array([a, b])
	var wild := a.distance_to(b) * 0.11
	for i in times:
		var finer := PackedVector3Array()
		for j in path.size() - 1:
			finer.append(path[j])
			finer.append((path[j] + path[j + 1]) * 0.5 + Vector3(_dice.randf_range(-wild, wild), _dice.randf_range(-wild, wild) * 0.3, _dice.randf_range(-wild, wild)))
		finer.append(path[path.size() - 1])
		path = finer
		wild *= 0.52
	return path


func _strip(tool: SurfaceTool, path: PackedVector3Array, width: float, bright: float, eye: Vector3) -> void:
	for i in path.size() - 1:
		var side := (path[i + 1] - path[i]).cross(eye - path[i]).normalized() * width * 0.5
		for corner: Array in [[i, -1], [i, 1], [i + 1, 1], [i, -1], [i + 1, 1], [i + 1, -1]]:
			var along := float(corner[0]) / (path.size() - 1)
			tool.set_uv(Vector2(corner[1] * 0.5 + 0.5, along))
			tool.set_color(Color(1, 1, 1, bright * (1.0 - along * 0.35)))
			tool.add_vertex(path[corner[0]] + side * corner[1] - from)
