extends "res://cinematics/effects/effect.gd"
## The sea is pressed down by the wind of the leap: a dark hollow, and a ring of foam that runs outward.

const REACH := 620.0
const RING := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform float radius = 0.1;
uniform float strength = 1.0;
float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise_at(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = noise_at(p * 38.0) * 0.6 + noise_at(p * 110.0) * 0.4;
	float r = length(p) + (n - 0.5) * 0.03;
	float crest = smoothstep(radius - 0.13, radius, r) * (1.0 - smoothstep(radius, radius + 0.022, r));
	float foam = crest * crest * smoothstep(0.25, 0.75, n + crest * 0.4);
	float hollow = (1.0 - smoothstep(radius * 0.7, radius, r)) * 0.42;
	ALBEDO = mix(vec3(0.012, 0.05, 0.07), vec3(0.86, 0.92, 0.94), foam);
	ROUGHNESS = mix(0.25, 0.7, foam);
	ALPHA = clamp(max(foam, hollow), 0.0, 1.0) * strength;
}
"""

var _material: ShaderMaterial


func _begin() -> void:
	_material = _shaded(RING)
	# After the water, which is drawn as something transparent too.
	_material.render_priority = 1
	var plate := PlaneMesh.new()
	plate.size = Vector2.ONE * REACH * 2.0
	_add(plate, _material).position.y = 2.5


func _show(part: float) -> void:
	_material.set_shader_parameter("radius", 0.06 + 0.8 * (1.0 - pow(1.0 - part, 1.7)))
	_material.set_shader_parameter("strength", _swell(part, 0.08, 0.75))
