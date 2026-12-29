extends Node3D
## What the effects of the cinematics share: their age, soft light and loose bits. It is no effect itself.

const Explosion := preload("res://effects/explosion.gd")
const GOLD := Color(1.0, 0.76, 0.34)

static var _soft: GradientTexture2D
static var _dust: ShaderMaterial

var from := Vector3.ZERO
var to := Vector3.ZERO
var seconds := 1.0
var age := 0.0
## How long bits may still fly after the end.
var tail := 0.0


func play(at: Vector3, toward: Vector3, length: float) -> void:
	from = at
	to = toward
	seconds = maxf(length, 0.01)
	global_position = from
	_begin()
	_show(0.0)


func _process(delta: float) -> void:
	age += delta
	if age > seconds + tail:
		queue_free()
	else:
		_show(minf(age / seconds, 1.0))


func _begin() -> void:
	pass


## `part` goes from 0 to 1 over the effect's time.
func _show(_part: float) -> void:
	pass


## How bright a flash may be.
func _flash() -> float:
	return 0.3 if Settings.get_value("reduced_flash") else 1.0


func _count(full: int) -> int:
	return maxi(full / 3, 1) if Settings.get_value("reduced_detail") else full


## Up and gone again: 0 at both ends, 1 between `rise` and `fall`.
func _swell(part: float, rise: float, fall: float) -> float:
	return smoothstep(0.0, rise, part) * (1.0 - smoothstep(fall, 1.0, part))


func _add(mesh: Mesh, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _shaded(code: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = code
	return material


## A soft round light that always faces the camera. Colours above 1 glow.
func _glow(color: Color, size: float) -> MeshInstance3D:
	if _soft == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
		ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = ramp
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(0.5, 0.0)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.billboard_keep_scale = true
	look.albedo_texture = _soft
	look.albedo_color = color
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	return _add(quad, look)


func _light(color: Color, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = reach
	light.light_energy = 0.0
	add_child(light)
	return light


func _ramp(offsets: Array, colors: Array) -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array(offsets)
	ramp.colors = PackedColorArray(colors)
	return ramp


func _bits(mesh: Mesh, count: int, lifetime: float, speed: Vector2, ramp: Gradient) -> CPUParticles3D:
	var bits := CPUParticles3D.new()
	bits.mesh = mesh
	bits.amount = _count(count)
	bits.lifetime = lifetime
	bits.one_shot = true
	bits.explosiveness = 0.95
	bits.direction = Vector3.UP
	bits.initial_velocity_min = speed.x
	bits.initial_velocity_max = speed.y
	bits.scale_amount_min = 0.5
	bits.scale_amount_max = 1.3
	bits.color_ramp = ramp
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bits)
	return bits


## Puffs with ragged edges, the same as in the game's explosion.
func _puff(size: float) -> QuadMesh:
	if _dust == null:
		_dust = _shaded(Explosion.CLOUD_SHADER)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = _dust
	return quad


## A thin three-sided splinter: bark, a chip of stone, a stalk.
func _chip(length: float, width: float, lit := true) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ends: Array[Vector3] = [Vector3(0.1 * width, length * 0.5, 0.0), Vector3(-0.2 * width, -length * 0.5, 0.1 * width)]
	var middle: Array[Vector3] = [Vector3(width * 0.5, length * 0.08, 0.0), Vector3(-width * 0.35, -length * 0.1, width * 0.3), Vector3(-width * 0.2, length * 0.02, -width * 0.35)]
	for i in 3:
		for corner: Vector3 in [ends[0], middle[i], middle[(i + 1) % 3], ends[1], middle[(i + 1) % 3], middle[i]]:
			tool.add_vertex(corner)
	tool.generate_normals()
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.roughness = 0.95
	look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	tool.set_material(look)
	return tool.commit()


## A turn of the node so that its -Z points along `way`.
func _facing(way: Vector3) -> Basis:
	if way.length() < 0.001:
		return Basis.IDENTITY
	return Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.FORWARD)


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else from + Vector3.BACK * 5.0
