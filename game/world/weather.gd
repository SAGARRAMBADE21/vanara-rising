class_name Weather
extends Node3D
## Rain, snow and fireflies around the camera.

var _rain: GPUParticles3D
var _snow: GPUParticles3D
var _flies: GPUParticles3D


func _init() -> void:
	top_level = true
	var drop := QuadMesh.new()
	drop.size = Vector2(0.014, 0.85)
	_rain = _make(5200, 0.9, Vector3(22, 1, 22), 15.0, drop, Color(0.72, 0.80, 0.90, 0.30), Vector3(-2, -24, -1), 0.5)
	(_rain.process_material as ParticleProcessMaterial).particle_flag_align_y = true
	var flake := QuadMesh.new()
	flake.size = Vector2(0.05, 0.05)
	_snow = _make(3600, 6.0, Vector3(24, 1, 24), 11.0, flake, Color(1, 1, 1, 0.85), Vector3(-1.4, -2.6, -0.8), 0.9)
	var fly := QuadMesh.new()
	fly.size = Vector2(0.05, 0.05)
	_flies = _make(150, 7.0, Vector3(20, 2.5, 20), 1.6, fly, Color(1.0, 0.82, 0.36, 1.0), Vector3(0, 0.05, 0), 0.7)
	var glow: StandardMaterial3D = fly.material
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.72, 0.25)
	glow.emission_energy_multiplier = 6.0


func set_amounts(rain: float, snow: float, flies: float, wind: float) -> void:
	for pair: Array in [[_rain, rain], [_snow, snow], [_flies, flies]]:
		var node: GPUParticles3D = pair[0]
		node.emitting = pair[1] > 0.02
		node.amount_ratio = clampf(pair[1], 0.05, 1.0)
	(_snow.process_material as ParticleProcessMaterial).gravity = Vector3(-1.4 - wind * 2.0, -2.6, -0.8 - wind)


func _make(count: int, seconds: float, area: Vector3, above: float, mesh: QuadMesh, colour: Color, pull: Vector3, wild: float) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.amount = count
	node.lifetime = seconds
	node.preprocess = seconds
	node.position.y = above
	node.emitting = false
	node.local_coords = false
	node.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var move := ParticleProcessMaterial.new()
	move.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	move.emission_box_extents = area
	move.direction = pull.normalized()
	move.spread = 4.0 if wild < 0.6 else 60.0
	move.initial_velocity_min = pull.length() * (0.85 if wild < 0.6 else 0.2)
	move.initial_velocity_max = pull.length() * (1.1 if wild < 0.6 else 0.6)
	move.gravity = Vector3.ZERO if wild < 0.6 else pull
	move.damping_min = 0.0 if wild < 0.6 else 1.0
	move.damping_max = 0.0 if wild < 0.6 else 2.0
	if wild > 0.6:
		move.turbulence_enabled = true
		move.turbulence_noise_strength = 1.2
		move.turbulence_noise_scale = 3.0
	node.process_material = move
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = colour
	look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if wild < 0.6 else BaseMaterial3D.BILLBOARD_ENABLED
	if wild > 0.6:
		look.albedo_texture = Mist.texture()
	mesh.material = look
	node.draw_pass_1 = mesh
	add_child(node)
	return node
