extends "res://cinematics/effects/effect.gd"
## The arrow of Rama: a shaft of gold with a long streak of light behind it. It arrives when its time is over.

const STREAK := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float strength = 1.0;
void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = 1.0 - UV.y;
	float core = pow(across, 6.0) * along;
	float halo = across * across * along * along * 0.35;
	ALBEDO = mix(vec3(1.0, 0.55, 0.16), vec3(1.0, 0.94, 0.75), core) * (1.0 + core * 3.0);
	ALPHA = (core + halo) * strength;
}
"""
const LENGTH := 9.0

var _streak: Node3D
var _material: ShaderMaterial
var _shaft: Node3D
var _head: MeshInstance3D
var _lamp: OmniLight3D


func _begin() -> void:
	tail = 0.45
	basis = _facing(to - from)
	_material = _shaded(STREAK)
	_streak = Node3D.new()
	add_child(_streak)
	for turn in 2:
		var strip := PlaneMesh.new()
		strip.size = Vector2(0.34, 1.0)
		strip.center_offset = Vector3(0.0, 0.0, 0.5)
		_add(strip, _material, _streak).rotation.z = turn * PI * 0.5
	var gold := StandardMaterial3D.new()
	gold.albedo_color = GOLD
	gold.metallic = 0.6
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = GOLD
	gold.emission_energy_multiplier = 1.5
	_shaft = Node3D.new()
	add_child(_shaft)
	var stick := CylinderMesh.new()
	stick.top_radius = 0.006
	stick.bottom_radius = 0.006
	stick.height = 0.85
	var body := _add(stick, gold, _shaft)
	body.rotation.x = -PI * 0.5
	body.position.z = 0.48
	var point := CylinderMesh.new()
	point.top_radius = 0.0
	point.bottom_radius = 0.018
	point.height = 0.09
	var tip := _add(point, gold, _shaft)
	tip.rotation.x = -PI * 0.5
	tip.position.z = 0.03
	for i in 3:
		var feather := QuadMesh.new()
		feather.size = Vector2(0.035, 0.14)
		var vane := _add(feather, gold, _shaft)
		vane.basis = Basis(Vector3.BACK, i * TAU / 3.0) * Basis(Vector3.RIGHT, PI * 0.5)
		vane.position = Vector3(0.0, 0.0, 0.82) + vane.basis.x * 0.02
		gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	_head = _glow(Color(1.6, 1.15, 0.6), 0.7)
	_lamp = _light(GOLD, 7.0)


func _show(part: float) -> void:
	global_position = from.lerp(to, part)
	var run := from.distance_to(to) * part
	_streak.scale.z = clampf(run, 0.01, LENGTH)
	var left := 1.0 - clampf((age - seconds) / tail, 0.0, 1.0)
	_material.set_shader_parameter("strength", left * lerpf(_flash(), 1.0, 0.5))
	_shaft.visible = part < 1.0
	_head.scale = Vector3.ONE * maxf(left, 0.01)
	_lamp.light_energy = 2.5 * left * _flash()
