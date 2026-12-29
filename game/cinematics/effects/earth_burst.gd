extends "res://cinematics/effects/effect.gd"
## Stone and earth thrown up, with dust that hangs in the air.


func _begin() -> void:
	tail = 0.6
	var stones := _bits(_chip(0.22, 0.17), 46, seconds * 0.8, Vector2(2.5, 8.5), _ramp([0.0, 0.85, 1.0], [Color(0.42, 0.37, 0.31), Color(0.33, 0.29, 0.25), Color(0.33, 0.29, 0.25, 0.0)]))
	stones.spread = 42.0
	stones.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	stones.emission_sphere_radius = 0.5
	stones.angle_max = 360.0
	stones.angular_velocity_min = -260.0
	stones.angular_velocity_max = 260.0
	var dust := _bits(_puff(1.5), 20, seconds, Vector2(0.8, 3.2), _ramp([0.0, 0.12, 0.5, 1.0], [Color(0.55, 0.48, 0.4, 0.0), Color(0.55, 0.48, 0.4, 0.55), Color(0.6, 0.55, 0.48, 0.3), Color(0.62, 0.58, 0.52, 0.0)]))
	dust.spread = 75.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.7
	dust.gravity = Vector3(0.0, 0.25, 0.0)
	dust.damping_min = 1.2
	dust.damping_max = 2.4
