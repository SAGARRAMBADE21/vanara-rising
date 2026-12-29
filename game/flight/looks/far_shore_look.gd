extends Node3D
## A green coast that rises to a mountain with three peaks, and fires along the water.

const FIRST := Vector3(-2600.0, 0.0, 10050.0)  # the corner nearest to the sea, on the right hand
const SIZE := Vector2(5200.0, 2600.0)
const CELLS := Vector2i(130, 65)
const LIGHTS := 220

var _noise := FastNoiseLite.new()


func build() -> void:
	_noise.seed = 3
	_noise.frequency = 0.0016
	_noise.fractal_octaves = 5
	_land()
	_lights()
	_sea()


func _height(x: float, z: float) -> float:
	var inland := z - FIRST.z - 260.0 - _noise.get_noise_2d(x * 1.6, 0.0) * 420.0
	var sides := smoothstep(0.0, 700.0, x - FIRST.x) * smoothstep(0.0, 700.0, FIRST.x + SIZE.x - x)
	var hills := (_noise.get_noise_2d(x, z) * 0.5 + 0.5) * 190.0 * smoothstep(60.0, 900.0, inland)
	var peaks := 0.0
	for peak: Vector3 in [Vector3(-520, 620, 11650), Vector3(-160, 520, 11800), Vector3(-900, 430, 11750)]:
		var near := maxf(1.0 - Vector2(x - peak.x, z - peak.z).length() / 720.0, 0.0)
		peaks = maxf(peaks, peak.y * near * near * (1.0 + _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.5))
	var land := 5.0 * smoothstep(0.0, 40.0, inland) + hills + peaks
	return lerpf(-12.0, land, sides * smoothstep(-40.0, 10.0, inland))


func _land() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in CELLS.y + 1:
		for i in CELLS.x + 1:
			var x := FIRST.x + SIZE.x * i / CELLS.x
			var z := FIRST.z + SIZE.y * j / CELLS.y
			var y := _height(x, z)
			var grain := _noise.get_noise_2d(x * 9.0, z * 9.0) * 0.5 + 0.5
			var colour := Color(0.05, 0.13, 0.05).lerp(Color(0.13, 0.23, 0.08), grain)
			colour = Color(0.62, 0.53, 0.38).lerp(colour, smoothstep(4.0, 11.0, y))
			tool.set_color(colour.lerp(Color(0.24, 0.22, 0.22), smoothstep(260.0, 420.0, y + grain * 90.0)))
			tool.add_vertex(Vector3(x, y, z))
	for j in CELLS.y:
		for i in CELLS.x:
			var a := j * (CELLS.x + 1) + i
			for k: int in [a, a + 1, a + CELLS.x + 1, a + 1, a + CELLS.x + 2, a + CELLS.x + 1]:
				tool.add_index(k)
	tool.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	_add(tool.commit(), material)


func _lights() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 9.0
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.billboard_keep_scale = true
	glow.albedo_texture = Mist.texture()
	glow.albedo_color = Color(3.0, 1.75, 0.7)
	glow.disable_fog = true
	quad.material = glow
	var lights := MultiMesh.new()
	lights.transform_format = MultiMesh.TRANSFORM_3D
	lights.mesh = quad
	lights.instance_count = LIGHTS
	var random := RandomNumberGenerator.new()
	random.seed = 9
	# In hamlets along the water, a few higher up.
	var hamlets: Array[float] = []
	for i in 14:
		hamlets.append(random.randf_range(FIRST.x + 700.0, FIRST.x + SIZE.x - 700.0))
	for i in LIGHTS:
		var x := hamlets[i % hamlets.size()] + random.randfn(0.0, 60.0)
		var z := FIRST.z
		while z < FIRST.z + 1500.0 and _height(x, z) < 6.0:
			z += 12.0
		z += absf(random.randfn(0.0, 90.0))
		var at := Vector3(x, _height(x, z) + 5.0, z)
		lights.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * random.randf_range(0.5, 1.2)), at))
	var node := MultiMeshInstance3D.new()
	node.multimesh = lights
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _sea() -> void:
	# The world's own sea ends at z = 6530.
	var plane := PlaneMesh.new()
	plane.size = Vector2(16000.0, 9000.0)
	var material := ShaderMaterial.new()
	material.shader = load("res://flight/looks/far_sea.gdshader")
	_add(plane, material).position = Vector3(0.0, -0.6, 11030.0)


func _add(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
