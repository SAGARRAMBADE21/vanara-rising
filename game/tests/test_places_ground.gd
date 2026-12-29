extends SceneTree

var terrain: Node3D
var water: Script
var trails: Image
var trunks := PackedVector3Array()
var checks := 0
var failed := false


func _initialize() -> void:
	await process_frame
	terrain = load("res://world/terrain.gd").new()
	water = load("res://world/water.gd")
	terrain.build()
	_read_trunks()
	# Read the original red channel before texture import processes transparent pixels.
	trails = Image.new()
	_check(trails.load_png_from_buffer(FileAccess.get_file_as_bytes(terrain.DIR + "ground.png")) == OK,
			"trail mask")
	for place: Dictionary in _data("places"):
		var id: String = place.id
		var at: Array = place.at
		_spot(id, at, place)
		if place.has("to"):
			_spot(id + " destination", place.to, place)
		for spot: Array in place.get("spots", []):
			_spot(id, spot, place)
			if id == "gajapushpi":
				_check(_trail(Vector2i(spot[0], spot[1])) < 0.1, "flower on trail %s" % [spot])
		for person: Dictionary in place.get("people", []):
			var point := at.duplicate()
			point[0] += person.offset[0]
			point[-1] += person.offset[1]
			_spot(id + " " + person.model, point, place)
	for fight: Dictionary in _data("encounters"):
		_spot(fight.id, fight.position, {}, true)
		for wave: Array in fight.waves:
			for enemy: Dictionary in wave:
				var point: Array = fight.position.duplicate()
				for axis in 3:
					point[axis] += enemy.offset[axis]
				_spot(fight.id + " " + enemy.kind, point, {}, true)
	terrain.free()
	if not failed:
		print("OK places_ground ", checks)
	quit(int(failed))


func _data(id: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/" + id + ".json"))


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ", message)
		failed = true


func _spot(id: String, coords: Array, place: Dictionary, fight := false) -> void:
	var label := "%s %s" % [id, coords]
	var pos := Vector2(coords[0], coords[-1])
	if coords.size() == 3 and (not fight or id.begins_with("watcher")):
		# The four floors specified in contracts.md, outside the terrain.
		var rooms := {-300: [0, 0, 3], -304: [10, -75, 22], -308: [-30, -130, 26], -306: [-10, -190, 24]}
		var room: Array = rooms.get(int(coords[1]), [])
		var gate: bool = coords[1] == -306 and pos == Vector2(10, -212)
		_check(coords[1] == int(coords[1]) and not room.is_empty() and (gate or
				pos.distance_to(Vector2(room[0], room[1])) <= room[2]), label + " outside cave floor")
		_check(fight or (not place.get("exempt", "").is_empty() and place.id in
				["enter_cave", "leave_cave", "cave_entry", "lamp_1", "lamp_2", "lamp_3",
				"watcher_passage", "ch5_swayamprabha", "cave_gate", "to_ledge"]),
				label + " unexpected cave coordinates")
		return
	var y: float = terrain.height_at(pos.x, pos.y)
	if fight:
		_check(coords.size() == 3 and absf(coords[1] - y) < 0.05, label + " wrong height")
	var slope := _slope(pos)
	_check(slope <= (10.0 if fight else 35.0), "%s slope %.1f" % [label, slope])
	_check(_dry(pos, y), label + " underwater")
	_check(_clear_of_trunks(pos), label + " blocked by tree trunk")
	if place.get("id") in ["red_cliffs_top", "cliff_summit", "conch_cliffs", "cliff_prince", "to_muster"] and pos.x > 540:
		_check(pos.distance_to(Vector2(560, 40)) <= 20 and not place.get("exempt", "").is_empty(),
				label + " outside climbing area")
	else:
		_check(_reachable(pos), label + " no walkable path to trail within 30 m")


func _read_trunks() -> void:
	var plants := load("res://world/plants.gd")
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plants.DIR + "plants.json"))
	var packed := FileAccess.get_file_as_bytes(plants.DIR + "plants.bin.gz")
	var bytes: int = info.count * plants.FLOATS * 4
	var data := packed.decompress(bytes, FileAccess.COMPRESSION_GZIP).to_float32_array()
	for kind: String in info.kinds:
		if not plants.TRUNKS.has(kind):
			continue
		var group: Dictionary = info.kinds[kind]
		for n in int(group.count):
			var i: int = (int(group.start) + n) * plants.FLOATS
			# WorldPlants._solid rounds each size before building the collision cylinder.
			var radius: float = plants.TRUNKS[kind][0] * snappedf(data[i + 14], 0.16)
			trunks.append(Vector3(data[i + 3], radius, data[i + 11]))
	_check(not trunks.is_empty(), "missing trunk data")


func _clear_of_trunks(pos: Vector2) -> bool:
	for trunk: Vector3 in trunks:
		var gap := trunk.y + 0.5
		if absf(trunk.x - pos.x) < gap and pos.distance_squared_to(Vector2(trunk.x, trunk.z)) < gap * gap:
			return false
	return true


func _dry(pos: Vector2, y: float) -> bool:
	return y > water.level_at(terrain, Vector3(pos.x, y, pos.y))


func _slope(pos: Vector2) -> float:
	return rad_to_deg(terrain.normal_at(pos.x, pos.y).angle_to(Vector3.UP))


func _trail(cell: Vector2i) -> float:
	var pixel := cell + trails.get_size() / 2
	return trails.get_pixelv(pixel).r if Rect2i(Vector2i.ZERO, trails.get_size()).has_point(pixel) else 0.0


func _reachable(pos: Vector2) -> bool:
	# Breadth first on the one-metre height grid. A close trail across a ravine doesn't count.
	var start := Vector2i(pos.round())
	var queue: Array[Vector2i] = [start]
	var dist := {start: pos.distance_to(Vector2(start))}
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		var p := Vector2(cell)
		if _slope(p) > 35.0 or not _dry(p, terrain.height_at(p.x, p.y)):
			continue
		if _trail(cell) >= 0.5:
			return true
		if dist[cell] + 1 <= 30:
			for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var next := cell + direction
				if not dist.has(next):
					dist[next] = dist[cell] + 1
					queue.append(next)
	return false
