extends Node3D
## A torn-off peak: steep above, broken rock below, and herbs that shine by themselves.

const WIDE := 4.6
const TALL := 6.0
const AROUND := 56
const UP := 26
const HERBS := 260

var _noise := FastNoiseLite.new()


func build() -> void:
	_noise.seed = 11
	_noise.frequency = 0.22
	_noise.fractal_octaves = 4
	_rock()
	_herbs()
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 1.0, 0.72)
	light.light_energy = 3.0
	light.omni_range = 14.0
	light.position.y = 3.0
	add_child(light)


## `up` is 0 at the lowest tip and 1 at the peak. The palm is at the origin.
func _surface(turn: float, up: float) -> Vector3:
	const WAIST := 0.3  # the widest place, where it broke from the ground
	var out: float
	if up < WAIST:
		out = pow(up / WAIST, 0.55)
	else:
		out = pow(1.0 - (up - WAIST) / (1.0 - WAIST), 0.85)
	var way := Vector3(cos(turn), 0.0, sin(turn))
	var rough := _noise.get_noise_3dv(way * WIDE * out + Vector3.UP * up * TALL * 1.4)
	var ridges := absf(_noise.get_noise_2d(cos(turn) * 9.0, sin(turn) * 9.0))
	var reach := WIDE * out * (1.0 + rough * 0.55 - ridges * 0.5 * smoothstep(WAIST, 0.6, up))
	return way * reach + Vector3.UP * (up * (TALL + 2.0) + rough * 0.7 * out)


func _rock() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in UP + 1:
		var up := float(row) / UP
		for i in AROUND + 1:
			var at := _surface(TAU * i / AROUND, up)
			var grain := _noise.get_noise_3dv(at * 3.0) * 0.5 + 0.5
			var stone := Color(0.17, 0.16, 0.18).lerp(Color(0.33, 0.30, 0.29), grain)
			var moss := Color(0.07, 0.15, 0.09).lerp(Color(0.14, 0.25, 0.12), grain)
			tool.set_color(stone.lerp(moss, smoothstep(0.3, 0.38, up) * (1.0 - smoothstep(0.75, 0.95, up))))
			tool.add_vertex(at)
	for row in UP:
		for i in AROUND:
			var a := row * (AROUND + 1) + i
			for k: int in [a, a + 1, a + AROUND + 1, a + 1, a + AROUND + 2, a + AROUND + 1]:
				tool.add_index(k)
	tool.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	add_child(node)


func _herbs() -> void:
	# Three crossed blades with a light at the tip, dark at the foot.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 3:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * blade / 3.0)
		for point: Array in [[way.cross(Vector3.UP) * 0.05, 0.05], [way.cross(Vector3.UP) * -0.05, 0.05], [way * 0.16 + Vector3.UP * 0.42, 1.0]]:
			tool.set_color(Color(0.5, 1.0, 0.72) * point[1])
			tool.add_vertex(point[0])
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(2.2, 2.2, 2.2)  # above 1, so that the bloom takes it up
	var herbs := MultiMesh.new()
	herbs.transform_format = MultiMesh.TRANSFORM_3D
	herbs.mesh = tool.commit()
	herbs.instance_count = HERBS
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for i in HERBS:
		var turn := random.randf() * TAU
		var up := random.randf_range(0.34, 0.85)
		var at := _surface(turn, up)
		var slope := (_surface(turn, up + 0.02) - at).cross(_surface(turn + 0.05, up) - at).normalized()
		var stand := (slope + Vector3.UP * 0.8).normalized()
		var side := stand.cross(Vector3.FORWARD).normalized()
		var size := random.randf_range(0.6, 1.5)
		herbs.set_instance_transform(i, Transform3D(Basis(side, stand, side.cross(stand)) * Basis(Vector3.UP, random.randf() * TAU) * Basis.from_scale(Vector3.ONE * size), at))
	var node := MultiMeshInstance3D.new()
	node.multimesh = herbs
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
