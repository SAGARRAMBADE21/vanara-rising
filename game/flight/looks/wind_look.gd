extends MeshInstance3D
## A current drawn as thin ribbons that wind around its middle. One mesh for each current.

const RIBBONS := 14
const CUTS := 6  # between two points of the line


func build(line: PackedVector3Array, radius: float) -> void:
	var curve := Curve3D.new()
	for i in line.size():
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]) / 6.0
		curve.add_point(line[i], -along, along)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces := (line.size() - 1) * CUTS
	var length := curve.get_baked_length()
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for ribbon in RIBBONS:
		var turn := TAU * ribbon / RIBBONS
		var out := radius * random.randf_range(0.45, 1.0)
		var phase := random.randf()
		var width := random.randf_range(0.10, 0.26)
		for i in pieces + 1:
			var t := float(i) / pieces
			var at := curve.sample_baked(t * length)
			var along := curve.sample_baked(maxf(t * length - 2.0, 0.0)).direction_to(curve.sample_baked(minf(t * length + 2.0, length)))
			var side := along.cross(Vector3.UP).normalized()
			var angle := turn + t * length / 70.0
			var spoke := side * cos(angle) + side.cross(along) * sin(angle)
			var edge := spoke.cross(along) * width
			for half: float in [-1.0, 1.0]:
				tool.set_color(Color(phase, 0, 0))
				tool.set_uv(Vector2(t, half * 0.5 + 0.5))
				tool.add_vertex(at + spoke * out + edge * half)
		var first := ribbon * (pieces + 1) * 2
		for i in pieces:
			var a := first + i * 2
			for k: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
				tool.add_index(k)
	mesh = tool.commit()
	var material := ShaderMaterial.new()
	material.shader = load("res://flight/looks/wind.gdshader")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
