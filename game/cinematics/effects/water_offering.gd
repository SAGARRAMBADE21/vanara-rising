extends "res://cinematics/effects/effect.gd"
## Water given to the sun: gold drops fall from the hands (`at`) to the lake (`to`) and draw rings there.

const RINGS := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float clock = 0.0;
uniform float strength = 0.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float wave = 0.0;
	for (int i = 0; i < 3; i++) {
		float t = fract(clock * 0.55 + float(i) / 3.0);
		wave += (1.0 - smoothstep(0.0, 0.035, abs(r - t))) * (1.0 - t) * (1.0 - t);
	}
	ALBEDO = vec3(1.0, 0.8, 0.5);
	ALPHA = wave * strength * 0.6;
}
"""

var _drops: CPUParticles3D
var _rings: ShaderMaterial


func _begin() -> void:
	tail = 1.2
	var fall := maxf(from.y - to.y, 0.05)
	var drop := SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.022
	drop.radial_segments = 8
	drop.rings = 4
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.metallic_specular = 1.0
	look.roughness = 0.05
	look.emission_enabled = true
	look.emission = Color(1.0, 0.72, 0.35)
	look.emission_energy_multiplier = 0.7
	drop.material = look
	_drops = _bits(drop, 46, sqrt(2.0 * fall / 9.8), Vector2(0.0, 0.12), _ramp([0.0, 1.0], [Color(1.0, 0.9, 0.7), Color(1.0, 0.86, 0.6)]))
	_drops.one_shot = false
	_drops.explosiveness = 0.0
	_drops.lifetime_randomness = 0.0
	_drops.spread = 60.0
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drops.emission_box_extents = Vector3(0.05, 0.005, 0.03)
	_drops.emitting = false
	var plate := PlaneMesh.new()
	plate.size = Vector2.ONE * 1.3
	_rings = _shaded(RINGS)
	_add(plate, _rings).global_position = to + Vector3.UP * 0.015


func _show(part: float) -> void:
	_drops.emitting = part > 0.12 and part < 0.85
	_rings.set_shader_parameter("clock", age)
	_rings.set_shader_parameter("strength", smoothstep(0.15, 0.3, part) * (1.0 - clampf((age - seconds) / tail, 0.0, 1.0)))
