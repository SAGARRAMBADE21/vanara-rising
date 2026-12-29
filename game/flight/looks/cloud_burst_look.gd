extends GPUParticles3D
## The puff of cloud that he leaves behind when he bursts forward.


func _init() -> void:
	amount = 26
	lifetime = 1.1
	one_shot = true
	explosiveness = 0.95
	emitting = false
	local_coords = false
	visibility_aabb = AABB(Vector3.ONE * -60.0, Vector3.ONE * 120.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var move := ParticleProcessMaterial.new()
	move.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	move.emission_ring_axis = Vector3.BACK
	move.emission_ring_radius = 2.4
	move.emission_ring_inner_radius = 0.8
	move.emission_ring_height = 1.0
	move.direction = Vector3.BACK
	move.spread = 70.0
	move.initial_velocity_min = 3.0
	move.initial_velocity_max = 9.0
	move.gravity = Vector3.ZERO
	move.damping_min = 4.0
	move.damping_max = 8.0
	move.angle_min = -180.0
	move.angle_max = 180.0
	move.scale_min = 0.7
	move.scale_max = 1.6
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	move.color_ramp = ramp
	process_material = move
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.albedo_texture = Mist.texture()
	look.vertex_color_use_as_albedo = true
	look.roughness = 1.0
	look.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 5.0
	quad.material = look
	draw_pass_1 = quad


func play(from: Transform3D) -> void:
	global_transform = from
	restart()
