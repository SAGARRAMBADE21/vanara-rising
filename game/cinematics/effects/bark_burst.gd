extends "res://cinematics/effects/effect.gd"
## Splinters and dust where the arrow leaves a trunk, thrown the way it flies.


func _begin() -> void:
	tail = 0.3
	var way := (to - from).normalized() if to != from else Vector3.UP
	var wood := _bits(_chip(0.16, 0.035), 34, seconds, Vector2(2.0, 7.5), _ramp([0.0, 0.8, 1.0], [Color(0.86, 0.66, 0.42), Color(0.5, 0.35, 0.22), Color(0.5, 0.35, 0.22, 0.0)]))
	wood.direction = way
	wood.spread = 32.0
	wood.particle_flag_align_y = true
	var dust := _bits(_puff(0.55), 9, seconds * 0.9, Vector2(0.6, 2.2), _ramp([0.0, 0.15, 1.0], [Color(0.72, 0.58, 0.42, 0.0), Color(0.72, 0.58, 0.42, 0.45), Color(0.72, 0.62, 0.5, 0.0)]))
	dust.direction = way
	dust.spread = 38.0
	dust.gravity = Vector3(0.0, 0.15, 0.0)
	dust.damping_min = 1.5
	dust.damping_max = 2.5
