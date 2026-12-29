class_name WorldWater
extends Node3D
## Rivers, lakes, the sea and the waterfalls, all built from world.json.

var _shader: Shader = load("res://world/shaders/water.gdshader")
var _waves: Texture2D = load("res://textures/water.webp")


func build(terrain: WorldTerrain) -> void:
	for id: String in terrain.info.rivers:
		var river: Dictionary = terrain.info.rivers[id]
		_river(id, river.points, float(river.half) + 5.0)
	for lake: Array in terrain.info.lakes:
		_lake(Vector3(lake[0], lake[1], lake[2]), float(lake[3]) * 1.35)
	_sea()
	for fall: Dictionary in terrain.info.falls:
		_fall(_v(fall.top), _v(fall.bottom), float(fall.width))


## The height of the water over a point, or -INF over dry land.
static func level_at(terrain: WorldTerrain, at: Vector3) -> float:
	var level := -INF
	if at.z > 640.0:
		level = 0.0
	for lake: Array in terrain.info.lakes:
		if Vector2(at.x - lake[0], at.z - lake[2]).length() < float(lake[3]) * 1.35:
			level = maxf(level, lake[1])
	for id: String in terrain.info.rivers:
		var points: Array = terrain.info.rivers[id].points
		var half := float(terrain.info.rivers[id].half) + 4.0
		for i in points.size():
			var p: Array = points[i]
			if absf(at.x - p[0]) < half and absf(at.z - p[2]) < half:
				level = maxf(level, p[1])
	return level


func _material(shallow: Color, deep: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("waves", _waves)
	material.set_shader_parameter("shallow", shallow)
	material.set_shader_parameter("deep", deep)
	return material


func _add(mesh: Mesh, material: Material, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _river(id: String, points: Array, half: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ACROSS := 6
	var run := 0.0
	for i in points.size():
		var here := _v(points[i])
		var before := _v(points[maxi(i - 1, 0)])
		var after := _v(points[mini(i + 1, points.size() - 1)])
		var along := (after - before)
		var drop := clampf(-along.y / maxf(Vector2(along.x, along.z).length(), 0.1) * 3.2, 0.0, 1.0)
		along.y = 0.0
		along = along.normalized()
		var side := Vector3(-along.z, 0.0, along.x)
		if i > 0:
			run += here.distance_to(before)
		for j in ACROSS + 1:
			var t := float(j) / ACROSS * 2.0 - 1.0
			st.set_color(Color(drop, 0.0, 0.0))
			st.set_uv(Vector2(t * half / 9.0, run / 9.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(here + side * t * half)
	for i in points.size() - 1:
		for j in ACROSS:
			var a := i * (ACROSS + 1) + j
			for k: int in [a, a + 1, a + ACROSS + 1, a + 1, a + ACROSS + 2, a + ACROSS + 1]:
				st.add_index(k)
	st.generate_tangents()
	var material := _material(Color(0.09, 0.27, 0.26), Color(0.012, 0.06, 0.075))
	material.set_shader_parameter("flows", true)
	material.set_shader_parameter("speed", 2.2)
	material.set_shader_parameter("clearness", 2.2)
	_add(st.commit(), material, "River_" + id)


func _lake(centre: Vector3, radius: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * radius * 2.0
	var material := _material(Color(0.07, 0.24, 0.26), Color(0.008, 0.05, 0.075))
	material.set_shader_parameter("wave_strength", 0.4)
	_add(mesh, material, "Lake").position = centre + Vector3.UP * 0.02


func _sea() -> void:
	var material := _material(Color(0.05, 0.26, 0.30), Color(0.006, 0.035, 0.065))
	material.set_shader_parameter("swell", 0.75)
	material.set_shader_parameter("wave_scale", 15.0)
	material.set_shader_parameter("wave_strength", 0.8)
	material.set_shader_parameter("clearness", 5.0)
	material.set_shader_parameter("foam_width", 1.8)
	var near := PlaneMesh.new()
	near.size = Vector2(2600.0, 900.0)
	near.subdivide_width = 380
	near.subdivide_depth = 140
	_add(near, material, "Sea").position = Vector3(0.0, 0.0, 1090.0)
	var far := PlaneMesh.new()
	far.size = Vector2(9000.0, 5000.0)
	_add(far, material, "SeaFar").position = Vector3(0.0, -0.6, 4030.0)


func _fall(top: Vector3, bottom: Vector3, width: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var out := bottom - top
	out.y = 0.0
	var forward := out.normalized() if out.length() > 0.1 else Vector3.BACK
	var side := Vector3(forward.z, 0.0, -forward.x)
	const DOWN := 24
	const ACROSS := 10
	for i in DOWN + 1:
		var t := float(i) / DOWN
		var at := top.lerp(bottom, 0.0)
		at += out * minf(sqrt(t) * 1.0, 1.0)
		at.y = lerpf(top.y, bottom.y, t * t * 0.35 + t * 0.65)
		for j in ACROSS + 1:
			var s := float(j) / ACROSS * 2.0 - 1.0
			st.set_uv(Vector2(float(j) / ACROSS, t))
			st.set_normal(forward)
			st.add_vertex(at + side * s * width * (0.5 + t * 0.12) + forward * (1.0 - s * s) * 0.9)
	for i in DOWN:
		for j in ACROSS:
			var a := i * (ACROSS + 1) + j
			for k: int in [a, a + 1, a + ACROSS + 1, a + 1, a + ACROSS + 2, a + ACROSS + 1]:
				st.add_index(k)
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shaders/waterfall.gdshader")
	material.set_shader_parameter("streaks", load("res://textures/falls.webp"))
	material.set_shader_parameter("tall", top.y - bottom.y)
	material.set_shader_parameter("wide", width)
	_add(st.commit(), material, "Fall")
	add_child(Mist.make(bottom + Vector3.UP * 1.0, Vector3(width * 0.6, 1.0, 3.0), 34, 5.0 + width * 0.35, Color(0.82, 0.9, 0.95, 0.16), 3.6, 1.4))


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
