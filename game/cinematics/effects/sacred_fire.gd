extends "res://cinematics/effects/effect.gd"
## The fire between two friends. The stones and the wood are the prop `vow_fire`.

var _lamp: OmniLight3D
var _halo: MeshInstance3D


func _begin() -> void:
	var flames := _bits(_puff(0.5), 34, 0.85, Vector2(0.7, 1.5), _ramp([0.0, 0.12, 0.45, 1.0], [Color(1.9, 1.2, 0.5, 0.0), Color(2.0, 1.15, 0.4, 0.9), Color(1.5, 0.45, 0.08, 0.65), Color(0.5, 0.08, 0.02, 0.0)]))
	_burning(flames, 0.24)
	flames.spread = 9.0
	flames.gravity = Vector3(0.0, 1.6, 0.0)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.75))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1.0, 0.25))
	flames.scale_amount_curve = shrink
	var smoke := _bits(_puff(0.9), 12, 2.8, Vector2(0.5, 0.9), _ramp([0.0, 0.3, 1.0], [Color(0.3, 0.27, 0.25, 0.0), Color(0.3, 0.28, 0.27, 0.13), Color(0.4, 0.4, 0.42, 0.0)]))
	_burning(smoke, 0.15)
	smoke.position.y = 0.9
	smoke.spread = 14.0
	smoke.gravity = Vector3(0.15, 0.3, 0.0)
	var embers := _bits(_chip(0.03, 0.01, false), 18, 1.9, Vector2(0.8, 2.1), _ramp([0.0, 0.7, 1.0], [Color(2.4, 1.2, 0.4), Color(1.8, 0.5, 0.1), Color(0.6, 0.1, 0.0, 0.0)]))
	_burning(embers, 0.25)
	embers.spread = 24.0
	embers.gravity = Vector3(0.1, 0.9, 0.05)
	_halo = _glow(Color(0.5, 0.24, 0.07), 3.2)
	_halo.position.y = 0.5
	_lamp = _light(Color(1.0, 0.58, 0.24), 9.0)
	_lamp.position.y = 0.75
	_lamp.shadow_enabled = not Settings.get_value("reduced_detail")


func _burning(bits: CPUParticles3D, radius: float) -> void:
	bits.one_shot = false
	bits.explosiveness = 0.0
	bits.preprocess = bits.lifetime
	bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bits.emission_sphere_radius = radius


func _show(_part: float) -> void:
	var flicker := 0.0 if Settings.get_value("reduced_flash") else sin(age * 11.0) * sin(age * 7.3 + 1.0) * 0.14 + sin(age * 3.1) * 0.08
	_lamp.light_energy = 3.2 * (1.0 + flicker)
	_lamp.position.x = flicker * 0.15
	_halo.scale = Vector3.ONE * (1.0 + flicker * 0.4)
