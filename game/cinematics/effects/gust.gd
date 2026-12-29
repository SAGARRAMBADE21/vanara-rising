extends "res://cinematics/effects/effect.gd"
## Wind that goes outward from one point: dust along the ground, leaves and grass above it.


func _begin() -> void:
	tail = 1.0
	var dust := _bits(_puff(1.9), 40, 1.7, Vector2(5.0, 10.0), _ramp([0.0, 0.2, 1.0], [Color(0.66, 0.6, 0.5, 0.0), Color(0.66, 0.6, 0.5, 0.24), Color(0.7, 0.66, 0.6, 0.0)]))
	_blow(dust)
	dust.damping_min = 3.0
	dust.damping_max = 5.0
	dust.gravity = Vector3(0.0, 0.3, 0.0)
	var leaves := _bits(_chip(0.09, 0.05), 70, 2.0, Vector2(4.0, 12.0), _ramp([0.0, 0.1, 0.8, 1.0], [Color(0.36, 0.4, 0.17, 0.0), Color(0.36, 0.4, 0.17), Color(0.5, 0.42, 0.2), Color(0.5, 0.42, 0.2, 0.0)]))
	_blow(leaves)
	leaves.damping_min = 1.5
	leaves.damping_max = 4.0
	leaves.gravity = Vector3(0.0, -0.7, 0.0)
	leaves.angle_max = 360.0
	leaves.angular_velocity_min = -520.0
	leaves.angular_velocity_max = 520.0


func _blow(bits: CPUParticles3D) -> void:
	bits.one_shot = false
	bits.explosiveness = 0.25
	bits.direction = Vector3(1.0, 0.0, 0.0)
	bits.spread = 180.0
	bits.flatness = 0.93
	bits.position.y = 0.35


func _show(part: float) -> void:
	if part >= 1.0:
		for bits in get_children():
			(bits as CPUParticles3D).emitting = false
