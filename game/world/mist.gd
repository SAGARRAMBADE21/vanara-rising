class_name Mist
extends RefCounted
## Soft drifting puffs for waterfalls, valleys, smoke and breath.

static var _texture: GradientTexture2D


static func texture() -> Texture2D:
	if _texture == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
		_texture = GradientTexture2D.new()
		_texture.gradient = ramp
		_texture.fill = GradientTexture2D.FILL_RADIAL
		_texture.fill_from = Vector2(0.5, 0.5)
		_texture.fill_to = Vector2(0.5, 0.0)
		_texture.width = 128
		_texture.height = 128
	return _texture


static func make(at: Vector3, area: Vector3, count: int, puff: float, colour: Color, seconds: float, rise: float) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.position = at
	node.amount = count
	node.lifetime = seconds
	node.preprocess = seconds
	node.randomness = 0.4
	node.visibility_aabb = AABB(-area - Vector3.ONE * puff * 2.0, (area + Vector3.ONE * puff * 2.0) * 2.0 + Vector3.UP * rise * seconds)
	node.visibility_range_end = 420.0
	var move := ParticleProcessMaterial.new()
	move.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	move.emission_box_extents = area
	move.direction = Vector3.UP
	move.spread = 60.0
	move.initial_velocity_min = rise * 0.4
	move.initial_velocity_max = rise
	move.gravity = Vector3(0.12, 0.0, 0.08)
	move.angle_min = -180.0
	move.angle_max = 180.0
	move.scale_min = 0.6
	move.scale_max = 1.3
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	move.color_ramp = fade_texture
	node.process_material = move
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * puff
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.albedo_texture = texture()
	look.albedo_color = colour
	look.vertex_color_use_as_albedo = true
	look.roughness = 1.0
	look.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 2.0
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 1.0
	look.distance_fade_max_distance = 6.0
	quad.material = look
	node.draw_pass_1 = quad
	return node
