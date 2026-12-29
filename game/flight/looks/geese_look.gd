extends MultiMeshInstance3D
## Bar-headed geese: long neck forward, dark wing tips. One mesh, the wings beat in the shader.

var _placed := false


func build(count: int) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Body from the tail to the bill: distance forward, height, half width.
	var rows: Array[Vector3] = [
		Vector3(-0.62, 0.03, 0.02), Vector3(-0.42, 0.02, 0.10), Vector3(-0.12, 0.0, 0.15), Vector3(0.16, 0.0, 0.13), Vector3(0.36, 0.03, 0.06),
		Vector3(0.62, 0.05, 0.035), Vector3(0.78, 0.06, 0.05), Vector3(0.86, 0.05, 0.03), Vector3(0.96, 0.03, 0.008),
	]
	const AROUND := 8
	for r in rows.size():
		for i in AROUND + 1:
			var turn := TAU * i / AROUND
			tool.set_color(Color(0, 1.0 if r >= 7 else 0.0, 0))
			tool.set_uv(Vector2.ZERO)
			tool.add_vertex(Vector3(cos(turn) * rows[r].z, rows[r].y + sin(turn) * rows[r].z, -rows[r].x))
	for r in rows.size() - 1:
		for i in AROUND:
			var a := r * (AROUND + 1) + i
			for k: int in [a, a + 1, a + AROUND + 1, a + 1, a + AROUND + 2, a + AROUND + 1]:
				tool.add_index(k)
	# Each wing: distance out, front edge, back edge.
	var wing: Array[Vector3] = [Vector3(0.08, 0.20, -0.20), Vector3(0.42, 0.27, -0.16), Vector3(0.74, 0.18, -0.13), Vector3(1.0, 0.02, -0.12), Vector3(1.12, -0.10, -0.14)]
	var first := rows.size() * (AROUND + 1)
	for side: float in [-1.0, 1.0]:
		for part in wing:
			for edge: float in [part.y, part.z]:
				tool.set_color(Color((part.x - 0.08) / 1.04, 1.0 if part.x >= 1.0 else 0.0, 0))
				tool.set_uv(Vector2.ZERO)
				tool.add_vertex(Vector3(side * part.x, 0.05, -edge))
		for i in wing.size() - 1:
			var a := first + i * 2
			for k: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
				tool.add_index(k)
		first += wing.size() * 2
	tool.generate_normals()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = tool.commit()
	multimesh.instance_count = count
	var material := ShaderMaterial.new()
	material.shader = load("res://flight/looks/goose.gdshader")
	material_override = material
	custom_aabb = AABB(Vector3(-500, 0, 0), Vector3(12000, 1500, 12000))


func place(places: Array[Transform3D]) -> void:
	for i in places.size():
		multimesh.set_instance_transform(i, places[i])
		if not _placed:
			multimesh.reset_instance_physics_interpolation(i)
	_placed = true
