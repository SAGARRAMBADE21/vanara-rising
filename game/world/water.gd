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
	material.set_shader_parameter("clearness", 1.9)
	material.set_shader_parameter("wave_strength", 0.30)
	_add(st.commit(), material, "River_" + id)


func _lake(centre: Vector3, radius: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * radius * 2.0
	var material := _material(Color(0.07, 0.24, 0.26), Color(0.008, 0.05, 0.075))
	material.set_shader_parameter("wave_strength", 0.13)
	_add(mesh, material, "Lake").position = centre + Vector3.UP * 0.02


func _sea() -> void:
	var material := _material(Color(0.05, 0.26, 0.30), Color(0.006, 0.035, 0.065))
	material.set_shader_parameter("swell", 0.75)
	material.set_shader_parameter("shore_low", 0.0)
	material.set_shader_parameter("wave_scale", 15.0)
	material.set_shader_parameter("wave_strength", 0.45)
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


## A fall is many strands: one broad sheet at the back and narrower ones before it, each breaking on its own ledges.
func _fall(top: Vector3, bottom: Vector3, width: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(top)
	var out := bottom - top
	out.y = 0.0
	var reach := out.length()
	var forward := out.normalized() if reach > 0.1 else Vector3.BACK
	var side := Vector3(forward.z, 0.0, -forward.x)
	var tall := top.y - bottom.y
	var ledges: Array[Vector2] = []      # where down the fall, how far it throws the water out
	for i in clampi(int(tall / 13.0), 1, 4):
		ledges.append(Vector2((i + rng.randf_range(0.35, 0.95)) / clampf(int(tall / 13.0) + 0.6, 1.6, 4.6), rng.randf_range(0.5, 1.5)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strands := 4 + int(width / 2.2)
	var base := 0
	for n in strands + 1:
		var broad := n == 0
		var across := 0.0 if broad else rng.randf_range(-0.46, 0.46) * width
		var half := width * 0.46 if broad else rng.randf_range(0.10, 0.24) * width
		var start: float = 0.0 if broad or rng.randf() < 0.65 else ledges[rng.randi() % ledges.size()].x
		var end: float = 1.0 if broad or rng.randf() < 0.8 else minf(start + rng.randf_range(0.35, 0.6), 1.0)
		var before := 0.0 if broad else rng.randf_range(0.25, 1.3)
		var drift := 0.0 if broad else rng.randf_range(-0.06, 0.06) * width
		var phase := rng.randf() * 7.0
		var down := maxi(int(tall * (end - start) / 1.1), 8)
		var wide := 14 if broad else 5
		for i in down + 1:
			var t := lerpf(start, end, float(i) / down)
			var kick := 0.0
			var spread := 1.0
			for ledge in ledges:
				var past := t - ledge.x - sin(across * 0.9 + ledge.x * 9.0) * 0.035
				if past > 0.0:
					kick += ledge.y * (1.0 - exp(-past * tall * 0.45))
					spread += 0.10
			var at := top + out * sqrt(t) + forward * (before + kick) + side * (across + drift * t + sin(t * 7.0 + phase) * 0.12 * half)
			at.y = lerpf(top.y + 0.25, bottom.y - 0.3, t)
			if t < 0.05:      # over the lip
				at -= forward * (1.0 - t / 0.05) * 1.6
				at.y -= (1.0 - t / 0.05) * -0.15
			for j in wide + 1:
				var s := float(j) / wide * 2.0 - 1.0
				var bulge := (1.0 - s * s) * 0.5 + sin(s * width * 0.8 + phase + t * 3.0) * 0.22
				st.set_uv(Vector2((s * half * spread + across) / 9.0 + phase, t * tall / 26.0))
				st.set_uv2(Vector2(float(j) / wide, inverse_lerp(start, end, t)))
				st.set_color(Color(t, 0.0 if broad else 1.0, fmod(phase, 1.0)))
				st.set_normal((forward + side * s * 0.6 + Vector3.UP * 0.25).normalized())
				st.add_vertex(at + side * s * half * spread + forward * bulge)
		for i in down:
			for j in wide:
				var a := base + i * (wide + 1) + j
				for k: int in [a, a + 1, a + wide + 1, a + 1, a + wide + 2, a + wide + 1]:
					st.add_index(k)
		base += (down + 1) * (wide + 1)
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shaders/waterfall.gdshader")
	material.set_shader_parameter("streaks", load("res://textures/falls.webp"))
	_add(st.commit(), material, "Fall")
	var throw := forward * (reach * 0.1 + 1.5)
	add_child(Mist.make(bottom + throw + Vector3.UP * 0.8, Vector3(width * 0.55, 0.6, 2.2), 40, 3.0 + width * 0.22, Color(0.86, 0.92, 0.96, 0.20), 2.8, 1.8))
	add_child(Mist.make(bottom + throw + Vector3.UP * tall * 0.16, Vector3(width * 0.7, tall * 0.1, 4.0), 22, 7.0 + width * 0.5, Color(0.82, 0.90, 0.95, 0.09), 6.0, 1.2))
	for ledge in ledges:
		var at := top + out * sqrt(ledge.x) + forward * (ledge.y + 0.6)
		at.y = lerpf(top.y, bottom.y, ledge.x + 0.03)
		add_child(Mist.make(at, Vector3(width * 0.4, 0.4, 0.5), 14, 1.6 + width * 0.12, Color(0.9, 0.95, 0.98, 0.15), 1.5, 0.6))


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
