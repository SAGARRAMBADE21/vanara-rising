extends "res://cinematics/effects/effect.gd"
## A loose line of white egrets, seen from afar.

const WING := """
shader_type spatial;
render_mode cull_disabled;
uniform float clock = 0.0;
varying float tip;
void vertex() {
	float phase = float(INSTANCE_ID) * 1.7;
	float rate = 9.5 + fract(float(INSTANCE_ID) * 0.618) * 2.0;
	// Now and then a bird glides for a moment.
	float beat = sin(clock * rate + phase) * smoothstep(-0.95, -0.4, sin(clock * 0.5 + phase * 2.0));
	tip = abs(VERTEX.x);
	VERTEX.y += tip * beat * 0.55 + tip * tip * 0.5 * cos(clock * rate + phase - 0.7);
	VERTEX.y -= beat * 0.04 * (1.0 - COLOR.a);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	BACKLIGHT = COLOR.rgb * 0.55;
}
"""
const WHITE := Color(0.93, 0.93, 0.9)
const DARK := Color(0.13, 0.12, 0.11)

var _material: ShaderMaterial
var _flock: MultiMesh
var _places: Array[Vector3] = []


func _begin() -> void:
	_material = _shaded(WING)
	basis = _facing(to - from)
	_flock = MultiMesh.new()
	_flock.transform_format = MultiMesh.TRANSFORM_3D
	_flock.mesh = _bird()
	_flock.instance_count = _count(17)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(from)
	for i in _flock.instance_count:
		var arm := (i + 1) / 2
		_places.append(Vector3((arm * 1.5 + dice.randf_range(-0.6, 0.6)) * (1.0 if i % 2 else -1.0), dice.randf_range(-0.9, 0.9), arm * 1.8 + dice.randf_range(-0.9, 0.9)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _flock
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-25, -8, -10), Vector3(50, 16, 45))
	add_child(node)


func _show(part: float) -> void:
	global_position = from.lerp(to, part) + Vector3.UP * sin(part * PI) * from.distance_to(to) * 0.04
	_material.set_shader_parameter("clock", age)
	for i in _places.size():
		var drift := Vector3(sin(age * 0.7 + i * 1.9), sin(age * 0.9 + i * 2.7), cos(age * 0.6 + i)) * 0.25
		_flock.set_instance_transform(i, Transform3D(Basis(Vector3.UP, sin(age * 0.5 + i) * 0.06), _places[i] + drift))


## Half a metre long with a metre of wings. -Z is forward.
func _bird() -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The body with its tucked neck, the bill and the trailing legs: rings from front to back as [z, y, radius, colour].
	var rings: Array = [[-0.42, 0.0, 0.002, Color(0.9, 0.66, 0.2)], [-0.32, 0.01, 0.012, Color(0.9, 0.66, 0.2)], [-0.31, 0.012, 0.028, WHITE], [-0.24, 0.012, 0.032, WHITE],
		[-0.17, -0.03, 0.045, WHITE], [-0.02, -0.005, 0.07, WHITE], [0.13, 0.0, 0.045, WHITE], [0.24, 0.005, 0.02, WHITE], [0.25, 0.0, 0.01, DARK], [0.5, -0.02, 0.006, DARK]]
	for i in rings.size() - 1:
		for j in 6:
			for corner: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var ring: Array = rings[corner[0]]
				var turn: float = corner[1] * TAU / 6.0
				tool.set_color(Color(ring[3], 0.0))
				tool.set_normal(Vector3(cos(turn), sin(turn), 0.0))
				tool.add_vertex(Vector3(cos(turn) * ring[2], ring[1] + sin(turn) * ring[2], ring[0]))
	# Each wing as [x, front z, back z], rounded at the hand.
	var wing: Array = [[0.03, -0.1, 0.1], [0.18, -0.15, 0.09], [0.32, -0.12, 0.1], [0.44, -0.05, 0.1], [0.5, 0.02, 0.08]]
	for side: float in [1.0, -1.0]:
		for i in wing.size() - 1:
			for corner: Array in [[i, 1], [i + 1, 1], [i + 1, 2], [i, 1], [i + 1, 2], [i, 2]]:
				tool.set_color(Color(WHITE, 1.0))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(Vector3(wing[corner[0]][0] * side, 0.03, wing[corner[0]][corner[1]]))
	return tool.commit()
