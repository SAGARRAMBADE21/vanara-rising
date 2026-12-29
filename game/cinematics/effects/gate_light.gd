extends "res://cinematics/effects/effect.gd"
## The white day outside the cave comes in, slowly, until nothing else is left.

var _heart: MeshInstance3D
var _halo: MeshInstance3D
var _lamp: OmniLight3D


func _begin() -> void:
	tail = 1.0
	_heart = _glow(Color(1.5, 1.45, 1.35), 3.0)
	_halo = _glow(Color(0.75, 0.8, 0.85), 11.0)
	_lamp = _light(Color(1.0, 0.97, 0.9), 16.0)
	_lamp.omni_attenuation = 0.7


func _show(part: float) -> void:
	var strength := part * part * lerpf(_flash(), 1.0, 0.5)
	_heart.scale = Vector3(0.35 + part * 0.9, 0.8 + part * 0.7, 1.0)
	_heart.transparency = 1.0 - strength
	_halo.transparency = 1.0 - strength * 0.8
	_lamp.light_energy = strength * 7.0
