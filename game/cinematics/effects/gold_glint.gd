extends "res://cinematics/effects/effect.gd"
## Light caught by gold: a small star, always the same size in the picture.

const STAR := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform float strength = 0.0;
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float rays = exp(-abs(p.x) * 42.0) * pow(max(1.0 - abs(p.y), 0.0), 3.0) + exp(-abs(p.y) * 42.0) * pow(max(1.0 - abs(p.x) * 1.5, 0.0), 3.0);
	float heart = exp(-r * r * 60.0);
	ALBEDO = mix(vec3(1.0, 0.72, 0.3), vec3(1.0, 0.96, 0.84), heart) * (1.0 + heart * 2.0);
	ALPHA = clamp((rays * 0.7 + heart + exp(-r * 7.0) * 0.22) * strength * (1.0 - smoothstep(0.8, 1.0, r)), 0.0, 1.0);
}
"""

var _star: MeshInstance3D
var _material: ShaderMaterial


func _begin() -> void:
	_material = _shaded(STAR)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_star = _add(quad, _material)
	_star.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)


func _show(part: float) -> void:
	var twinkle := 0.75 + 0.25 * sin(age * 5.3) * sin(age * 2.1 + 0.6)
	_material.set_shader_parameter("strength", _swell(part, 0.25, 0.55) * twinkle * lerpf(_flash(), 1.0, 0.4))
	_star.scale = Vector3.ONE * maxf(_eye().distance_to(from) * 0.13, 0.01)
