extends "res://cinematics/effects/effect.gd"
## The arrow of light arrives: a flower of gold that opens and sinks. No blood, no wound.

var _heart: MeshInstance3D
var _halo: MeshInstance3D
var _lamp: OmniLight3D


func _begin() -> void:
	tail = 0.2
	var strength := _flash()
	_heart = _glow(Color(2.2, 1.8, 1.2) * strength, 1.5)
	_halo = _glow(Color(1.0, 0.6, 0.2) * strength, 4.5)
	_lamp = _light(GOLD, 10.0)
	var sparks := _bits(_chip(0.07, 0.012, false), 60, seconds, Vector2(0.8, 4.2), _ramp([0.0, 0.35, 1.0], [Color(2.2, 1.8, 1.1), Color(1.7, 0.95, 0.3), Color(1.0, 0.4, 0.05, 0.0)]))
	sparks.spread = 180.0
	sparks.gravity = Vector3(0.0, -1.2, 0.0)
	sparks.damping_min = 1.0
	sparks.damping_max = 2.5
	sparks.particle_flag_align_y = true


func _show(part: float) -> void:
	var left := pow(1.0 - part, 2.5)
	_heart.scale = Vector3.ONE * maxf(left * (0.6 + 0.4 * smoothstep(0.0, 0.06, part)), 0.01)
	_halo.scale = Vector3.ONE * maxf(smoothstep(0.0, 0.12, part) * (1.0 - smoothstep(0.12, 1.0, part)), 0.01)
	_lamp.light_energy = 6.0 * left * _flash()
