extends "res://cinematics/effects/effect.gd"
## Wings of light for Sampati, facing `to`. A goal within 1.5 m only gives the direction: the wings grow, feather by feather.
## A goal further off is flown to with open wings, together with the actor.

const FEATHER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float strength = 1.0;
void fragment() {
	float side = abs(UV.x * 2.0 - 1.0);
	float edge = 0.95 * sqrt(clamp(UV.y * 9.0, 0.0, 1.0)) * sqrt(clamp((1.0 - UV.y) * 3.2, 0.0, 1.0));
	float inside = 1.0 - smoothstep(edge - 0.12, edge, side);
	float barbs = 0.72 + 0.28 * sin((UV.y * 2.0 + side) * 90.0);
	float shaft = 1.0 - smoothstep(0.02, 0.09, side);
	ALBEDO = mix(vec3(1.0, 0.5, 0.14), vec3(1.0, 0.88, 0.58), max(shaft, UV.y * 0.6)) * (0.8 + shaft * 1.6);
	ALPHA = inside * (barbs * 0.3 + shaft * 0.35) * strength * COLOR.a;
}
"""
## Where the arm of a wing goes, from the shoulder to the hand.
const ARM: Array[Vector3] = [Vector3(0.35, 0.0, 0.0), Vector3(1.35, 0.35, -0.35), Vector3(2.35, 0.3, 0.05)]
const LONG := 11
const SHORT := 13

var _wings: Array[Node3D] = []
var _feathers: Array[Dictionary] = []
var _material: ShaderMaterial
var _halo: MeshInstance3D
var _lamp: OmniLight3D
var _flies := false
var _beats := 1.0


func _begin() -> void:
	_flies = from.distance_to(to) > 1.5
	basis = _facing((to - from) * Vector3(1, 0.4 if _flies else 0.0, 1))
	# Whole beats, so that one flight continues where the last ended.
	_beats = maxf(roundf(seconds * 1.1), 1.0)
	_material = _shaded(FEATHER)
	var blade := PlaneMesh.new()
	blade.size = Vector2(1.0, 1.0)
	blade.center_offset = Vector3(0.0, 0.0, 0.5)
	for side in 2:
		var wing := Node3D.new()
		add_child(wing)
		_wings.append(wing)
		for i in LONG:
			var t := float(i) / (LONG - 1)
			_feather(wing, blade, ARM[1].lerp(ARM[2], 0.35 + t * 0.65), lerpf(0.12, 1.32, pow(t, 0.8)), lerpf(1.7, 2.5, sin(t * 2.3)), 0.34, 0.35 + t * 0.55)
		for i in SHORT:
			var t := float(i) / (SHORT - 1)
			var root := ARM[0].lerp(ARM[1], t * 1.6) if t < 0.625 else ARM[1].lerp(ARM[2], (t - 0.625) * 1.2)
			_feather(wing, blade, root + Vector3(0, 0.03, 0), lerpf(-0.12, 0.16, t), lerpf(1.1, 1.6, t), 0.32, 0.1 + t * 0.5)
			_feather(wing, blade, root + Vector3(0, 0.07, -0.05), lerpf(-0.05, 0.3, t), 0.62, 0.24, t * 0.5)
	_halo = _glow(Color(0.4, 0.22, 0.07), 7.5)
	_lamp = _light(GOLD, 12.0)
	if not _flies:
		var motes := _bits(_chip(0.05, 0.012, false), 50, 2.6, Vector2(0.2, 0.9), _ramp([0.0, 0.2, 1.0], [Color(1.8, 1.2, 0.5, 0.0), Color(1.8, 1.2, 0.5), Color(1.2, 0.6, 0.1, 0.0)]))
		motes.one_shot = false
		motes.explosiveness = 0.0
		motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		motes.emission_box_extents = Vector3(3.0, 0.6, 0.6)
		motes.gravity = Vector3(0.0, 0.5, 0.0)


func _feather(wing: Node3D, blade: Mesh, root: Vector3, fan: float, length: float, width: float, start: float) -> void:
	var node := _add(blade, _material, wing)
	node.position = root
	_feathers.append({"node": node, "fan": fan, "size": Vector3(width, 1.0, length), "start": start})


func _show(part: float) -> void:
	var grown := 1.0 if _flies else smoothstep(0.0, 1.0, minf(part / 0.75, 1.0))
	if _flies:
		global_position = from.lerp(to, part)
	for feather: Dictionary in _feathers:
		var out := smoothstep(feather.start * 0.6, feather.start * 0.6 + 0.4, grown)
		var node: MeshInstance3D = feather.node
		# Folded feathers point back and down, open ones spread like fingers.
		node.basis = Basis(Vector3.UP, feather.fan * lerpf(0.25, 1.0, out)) * Basis(Vector3.RIGHT, lerpf(0.9, 0.08, out)) * Basis.from_scale(feather.size * Vector3(lerpf(0.4, 1.0, out), 1.0, maxf(out, 0.01)))
		node.visible = out > 0.01
	var beat := sin(part * _beats * TAU) if _flies else sin(age * 1.3) * 0.12 * grown
	var lift := beat * 0.62 + 0.12 if _flies else lerpf(-0.75, 0.24, grown) + beat
	# While they grow, the wings hang open toward the viewer like those of a bird that dries itself. Just before the leap they turn flat.
	var ready := 1.0 if _flies else smoothstep(0.92, 1.0, part)
	lift = lerpf(lift, 0.12, 0.0 if _flies else ready)
	for i in 2:
		_wings[i].basis = Basis(Vector3.BACK, lift if i == 0 else -lift) * Basis(Vector3.RIGHT, lerpf(1.25, 0.1, ready)) * Basis.from_scale(Vector3(1.0 if i == 0 else -1.0, 1.0, 1.0))
	var strength := lerpf(0.55, 1.0, grown)
	_material.set_shader_parameter("strength", strength)
	_halo.scale = Vector3.ONE * maxf(grown * (1.0 + 0.06 * sin(age * 2.0)), 0.01)
	_lamp.light_energy = grown * 3.0
