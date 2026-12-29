extends MultiMeshInstance3D
## Stand-in: soft dark puffs, all towers in one draw call.

const PUFFS := 40


func build(towers: Array, foot: float, random: RandomNumberGenerator) -> void:
	var quad := QuadMesh.new()
	quad.material = _material()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = towers.size() * PUFFS
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var i := 0
	for tower in towers:
		for puff in PUFFS:
			var up := float(puff) / (PUFFS - 1)
			# Narrower in the middle, wide at the foot and at the crown.
			var spread: float = tower.radius * lerpf(0.7, 1.0, absf(up * 2.0 - 1.0))
			var size := spread * random.randf_range(1.3, 1.9)
			var out := Vector3.RIGHT.rotated(Vector3.UP, puff * 2.4) * spread * random.randf_range(0.3, 0.7)
			# The puff's soft edge ends at the height where the tower ends.
			var height := lerpf(-foot, tower.top - size * 0.35, up)
			var at: Vector3 = tower.at + out + Vector3.UP * height
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
			var shade := lerpf(0.10, 0.27, up) * random.randf_range(0.85, 1.15)
			multimesh.set_instance_color(i, Color(shade, shade * 1.05, shade * 1.2))
			i += 1


func _material() -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = Mist.texture()
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	# Fades close to the eye, so a tower never fills the picture.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 2.0
	look.distance_fade_max_distance = 14.0
	return look
