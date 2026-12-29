class_name WorldPlants
extends Node3D
## Trees, bushes and stones from the placement data, in squares. Each square is drawn only when it is near enough,
## and the shaders pick the detail level for each single plant.

const DIR := "res://world/terrain/"
const NATURE := "res://models/nature/"
const FLOATS := 16
# kind: trunk radius at size 1, trunk height at size 1
const TRUNKS := {"giant": [1.6, 16.0], "banyan": [1.55, 5.0], "pine": [0.36, 12.0], "pine2": [0.28, 9.0], "sal": [0.42, 9.0], "broad": [0.48, 3.5],
	"broad2": [0.38, 3.0], "palm": [0.24, 6.0], "palm2": [0.22, 5.0], "bare": [0.48, 4.0]}
# kind: where the simple shape takes over, where it ends
const SMALL := {"bush": [24.0, 95.0], "bush_b": [24.0, 95.0], "bush_red": [24.0, 95.0], "banana": [30.0, 110.0], "fern": [16.0, 52.0], "log": [110.0, 110.0], "lotus": [90.0, 90.0]}
const STONES := {"rock_a": 1.0, "rock_b": 1.0, "rock_c": 1.0}
const CLIFFS := ["cliff_a", "cliff_b", "cliff_c", "cliff_d"]
const FAR_CELL := 128
const SHADOW := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
const NO_SHADOW := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const ONLY_SHADOW := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

var near_to := 40.0
var mid_to := 150.0
var far_to := 1500.0

var _info: Dictionary
var _data: PackedFloat32Array
var _meshes := {}
var _materials := {}
var _textures := {}


func build() -> void:
	_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "plants.json"))
	var packed := FileAccess.get_file_as_bytes(DIR + "plants.bin.gz")
	_data = packed.decompress(int(_info.count) * FLOATS * 4, FileAccess.COMPRESSION_GZIP).to_float32_array()
	var quality: String = Settings.get_value("quality")
	near_to = {"low": 28.0, "medium": 38.0, "ultra": 62.0}.get(quality, 40.0)
	mid_to = {"low": 90.0, "medium": 120.0, "ultra": 180.0}.get(quality, 125.0)
	_collect(NATURE + "trees.glb")
	_collect(NATURE + "plants.glb")
	_collect(NATURE + "cliffs.glb")
	var cards := {}
	for kind: String in _info.kinds:
		var entry: Dictionary = _info.kinds[kind]
		if TRUNKS.has(kind):
			_near_squares(kind, entry)
			_squares(kind, 1, entry, near_to, mid_to, NO_SHADOW)
			_squares(kind, 2, entry, 0.0, mid_to, ONLY_SHADOW)     # a light shape of its own throws the shadow
			_gather(kind, entry, cards)
		elif STONES.has(kind):
			_squares(kind, 0, entry, 0.0, 40.0, SHADOW)
			_squares(kind, 1, entry, 40.0, 170.0, NO_SHADOW)
		elif kind in CLIFFS:
			_squares(kind, 0, entry, 0.0, 48.0, SHADOW)
			_squares(kind, 1, entry, 48.0, 620.0, NO_SHADOW)
		else:
			_squares(kind, 0, entry, 0.0, SMALL[kind][0], SHADOW)
			if SMALL[kind][1] > SMALL[kind][0]:
				_squares(kind, 1, entry, SMALL[kind][0], SMALL[kind][1], NO_SHADOW if kind == "fern" else SHADOW)
	_cards(cards)
	_solid()


func _collect(path: String) -> void:
	var scene: Node = (load(path) as PackedScene).instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(node.name)] = (node as MeshInstance3D).mesh
	scene.free()


func _texture(id: String) -> Resource:
	if not _textures.has(id):
		_textures[id] = load("res://textures/" + id)
	return _textures[id]


func _material(id: String, from: float, to: float) -> ShaderMaterial:
	var key := "%s %d %d" % [id, from, to]
	if _materials.has(key):
		return _materials[key]
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shaders/%s.gdshader" % id)
	material.set_shader_parameter("near_from", from)
	material.set_shader_parameter("far_to", to)
	material.set_shader_parameter("noise_map", _texture("noise.webp"))
	match id:
		"leaf_shadow":
			material.set_shader_parameter("leaves", _texture("leaves_colour.webp"))
		"leaf":
			material.set_shader_parameter("leaves", _texture("leaves_colour.webp"))
			material.set_shader_parameter("details", _texture("leaves_detail.jpg"))
		"bark":
			material.set_shader_parameter("colours", _texture("bark_colour.webp"))
			material.set_shader_parameter("details", _texture("bark_detail.jpg"))
		"cliff", "rock":
			material.set_shader_parameter("colours", _texture("ground_colour.webp"))
			material.set_shader_parameter("details", _texture("ground_detail.jpg"))
			material.set_shader_parameter("size", 1.0 if id == "cliff" else 0.7)
	_materials[key] = material
	return material


func _multi(mesh: Mesh, buffer: PackedFloat32Array, box: AABB) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = buffer.size() / FLOATS
	multi.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.custom_aabb = box
	return node


func _squares(kind: String, lod: int, entry: Dictionary, from: float, to: float, shadows: GeometryInstance3D.ShadowCastingSetting) -> void:
	var mesh := _dressed(kind, lod, from, to)
	var cell: float = entry.cell
	var reach := mesh.get_aabb().get_longest_axis_size() * 1.3
	for square: Array in entry.cells:
		var start := (int(entry.start) + int(square[2])) * FLOATS
		var buffer := _data.slice(start, start + int(square[3]) * FLOATS)
		var box := _box(buffer, reach)
		var node := _multi(mesh, buffer, box)
		var half := box.size.length() * 0.5
		node.visibility_range_begin = maxf(from - half - 6.0, 0.0)
		node.visibility_range_end = to + half
		node.cast_shadow = shadows
		add_child(node)


func _dressed(kind: String, lod: int, from: float, to: float) -> Mesh:
	var source: Mesh = _meshes["%s_%d" % [kind, lod]]
	var mesh: Mesh = source.duplicate()
	for s in mesh.get_surface_count():
		var id := "cliff" if kind in CLIFFS else String(source.surface_get_material(s).resource_name)
		if lod == 2:
			id += "_shadow"
		mesh.surface_set_material(s, _material(id, from, to))
	return mesh


# The near shapes are heavy, so only the trees that are really near exist: each one by itself, so that the view can leave it out.
const NEAR_CELL := 64.0
const HALF := 1024.0
const NEAR_STEP := 3.0
var _near_grid := {}      # square: list of [kind, first number, count]
var _near_mesh := {}
var _near := {}           # number of the plant: node
var _near_at := Vector3(INF, INF, INF)


func _near_squares(kind: String, entry: Dictionary) -> void:
	_near_mesh[kind] = _dressed(kind, 0, 0.0, near_to)
	for square: Array in entry.cells:
		var key := Vector2i(square[0], square[1])
		if not _near_grid.has(key):
			_near_grid[key] = []
		_near_grid[key].append([kind, int(entry.start) + int(square[2]), int(square[3])])


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(_near_at) < NEAR_STEP * NEAR_STEP:
		return
	_near_at = camera.global_position
	var reach := near_to + NEAR_STEP
	var wanted := {}
	var here := Vector2(_near_at.x, _near_at.z) + Vector2(HALF, HALF)      # squares are counted from the corner of the land
	var low := Vector2i(((here - Vector2(reach, reach)) / NEAR_CELL).floor())
	var high := Vector2i(((here + Vector2(reach, reach)) / NEAR_CELL).floor())
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			for part: Array in _near_grid.get(Vector2i(x, z), []):
				for n in range(part[1], int(part[1]) + int(part[2])):
					var i := n * FLOATS
					if Vector3(_data[i + 3], _data[i + 7], _data[i + 11]).distance_squared_to(_near_at) < reach * reach:
						wanted[n] = part[0]
	for n: int in _near.keys():
		if not wanted.has(n):
			_near[n].queue_free()
			_near.erase(n)
	for n: int in wanted:
		if not _near.has(n):
			var mesh: Mesh = _near_mesh[wanted[n]]
			var buffer := _data.slice(n * FLOATS, (n + 1) * FLOATS)
			var node := _multi(mesh, buffer, _box(buffer, mesh.get_aabb().get_longest_axis_size() * 1.1))
			node.cast_shadow = NO_SHADOW
			_near[n] = node
			add_child(node)


func _box(buffer: PackedFloat32Array, reach: float) -> AABB:
	var low := Vector3(INF, INF, INF)
	var high := -low
	for i in range(0, buffer.size(), FLOATS):
		var at := Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11])
		low = low.min(at)
		high = high.max(at)
	var by := Vector3(reach * 0.6, reach, reach * 0.6)
	return AABB(low - by, high - low + by * 2.0)


func _gather(kind: String, entry: Dictionary, cards: Dictionary) -> void:
	var info: Dictionary = _card_info().trees[kind]
	var size: float = info.size
	for square: Array in entry.cells:
		var key := Vector2i(int(square[0]) * int(entry.cell) / FAR_CELL, int(square[1]) * int(entry.cell) / FAR_CELL)
		if not cards.has(key):
			cards[key] = PackedFloat32Array()
		var list: PackedFloat32Array = cards[key]
		var start := (int(entry.start) + int(square[2])) * FLOATS
		for i in range(start, start + int(square[3]) * FLOATS, FLOATS):
			var turn := fposmod(atan2(-_data[i + 8], _data[i]) / TAU, 1.0) * 0.999
			list.append_array([1.0, 0.0, 0.0, _data[i + 3], 0.0, 1.0, 0.0, _data[i + 7], 0.0, 0.0, 1.0, _data[i + 11],
				_data[i + 12], float(info.cell) + turn, size * _data[i + 14], size * _data[i + 15]])
		cards[key] = list


var _cards_json: Dictionary


func _card_info() -> Dictionary:
	if _cards_json.is_empty():
		_cards_json = JSON.parse_string(FileAccess.get_file_as_string(NATURE + "cards.json"))
	return _cards_json


func _cards(cards: Dictionary) -> void:
	var material := _material("card", mid_to, far_to)
	material.set_shader_parameter("card_colour", load(NATURE + "cards_colour.webp"))
	material.set_shader_parameter("card_normal", load(NATURE + "cards_normal.jpg"))
	material.set_shader_parameter("grid", Vector2(_card_info().sides, _card_info().rows))
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0.0, 0.5, 0.0)
	quad.material = material
	for key: Vector2i in cards:
		var buffer: PackedFloat32Array = cards[key]
		var box := _box(buffer, 38.0)
		var node := _multi(quad, buffer, box)
		var half := box.size.length() * 0.5
		node.visibility_range_begin = maxf(mid_to - half - 6.0, 0.0)
		node.visibility_range_end = far_to + half
		node.cast_shadow = NO_SHADOW
		add_child(node)


## Trunks and big stones stop bodies. Straight to the physics server: one body for each square.
func _solid() -> void:
	var bodies := {}
	for kind: String in _info.kinds:
		var trunk := TRUNKS.has(kind)
		var stone := STONES.has(kind)
		var cliff := kind in CLIFFS
		if not trunk and not stone and not cliff and kind != "log":
			continue
		var entry: Dictionary = _info.kinds[kind]
		var shapes := {}
		var points := PackedVector3Array()
		if not trunk:
			points = _meshes["%s_%d" % [kind, 0 if kind == "log" else 1]].get_faces()
			var seen := {}
			for p in points:
				seen[p.snappedf(0.02)] = true
			points = PackedVector3Array(seen.keys())
		for square: Array in entry.cells:
			var key := Vector2i(square[0], square[1]) * int(entry.cell) / 64
			for n in int(square[3]):
				var i := (int(entry.start) + int(square[2]) + n) * FLOATS
				var size := _data[i + 14]
				if stone and size < 0.42:
					continue
				if not bodies.has(key):
					var body := PhysicsServer3D.body_create()
					PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
					PhysicsServer3D.body_set_collision_layer(body, 1)
					PhysicsServer3D.body_set_collision_mask(body, 0)
					PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
					bodies[key] = body
				var step := snappedf(size, 0.16)
				if not shapes.has(step):
					shapes[step] = _trunk(kind, step) if trunk else (_face(kind, step) if cliff else _hull(points, step))
				var axes := Basis(Vector3(_data[i], _data[i + 4], _data[i + 8]).normalized(), Vector3(_data[i + 1], _data[i + 5], _data[i + 9]).normalized(), Vector3(_data[i + 2], _data[i + 6], _data[i + 10]).normalized())
				var at := Vector3(_data[i + 3], _data[i + 7], _data[i + 11])
				if trunk:
					at += axes.y * (TRUNKS[kind][1] * step * 0.5)
				PhysicsServer3D.body_add_shape(bodies[key], shapes[step].get_rid(), Transform3D(axes, at))
		_shapes.append_array(shapes.values())
	for body: RID in bodies.values():
		PhysicsServer3D.body_set_space(body, get_world_3d().space)
		_bodies.append(body)


var _bodies: Array[RID] = []
var _shapes: Array = []


func _trunk(kind: String, size: float) -> Shape3D:
	var shape := CylinderShape3D.new()
	shape.radius = TRUNKS[kind][0] * size
	shape.height = TRUNKS[kind][1] * size
	return shape


func _face(kind: String, size: float) -> Shape3D:
	var faces: PackedVector3Array = _meshes[kind + "_1"].get_faces()
	for i in faces.size():
		faces[i] *= size
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape


func _hull(points: PackedVector3Array, size: float) -> Shape3D:
	var shape := ConvexPolygonShape3D.new()
	var scaled := PackedVector3Array()
	for p in points:
		scaled.append(p * size)
	shape.points = scaled
	return shape


func _exit_tree() -> void:
	for body in _bodies:
		PhysicsServer3D.free_rid(body)
	_bodies.clear()
