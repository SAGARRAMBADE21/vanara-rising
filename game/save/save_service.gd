extends Node

const VERSION := 1
const Flags := preload("res://save/world_flags.gd")

class LiveFlags extends Flags:
	func record(key: String) -> bool:
		if not super.record(key):
			return false
		Events.flag_recorded.emit(key)
		return true


var folder := "user://saves"
var flags := LiveFlags.new()
var checkpoint_id: StringName
var checkpoint_position := Vector3.ZERO
var checkpoint_yaw := 0.0
var _loading := false
var _recovered := {}
# Includes snapshots taken when a zone leaves between checkpoints.
var _progress := {}
var _arrivals: Array[Node] = []
var _retiring: Dictionary[int, bool] = {}


func _ready() -> void:
	Events.checkpoint_reached.connect(_on_checkpoint)
	Events.chapter_completed.connect(func(_id: StringName) -> void: _autosave())
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if not _has_save_methods(node):
		return
	var leaving := _on_leaving.bind(node)
	var returning := node.tree_exiting.is_connected(leaving)
	if not returning:
		node.tree_exiting.connect(leaving)
	if _loading:
		_arrivals.append(node)
	elif not _progress.is_empty():
		_arrivals.append(node)
		# A detached node normally gets no second ready signal.
		if returning:
			_restore_arrivals()
			return
		# Wait for the entire new branch, including siblings in group player.
		var branch := node
		while branch.get_parent() and not branch.get_parent().is_node_ready():
			branch = branch.get_parent()
		if not branch.ready.is_connected(_restore_arrivals):
			branch.ready.connect(_restore_arrivals, CONNECT_ONE_SHOT)


# Scene changes can free the previous world after the next journey begins.
func _retire_world(nodes: Array[Node]) -> void:
	_retiring.clear()
	for node in nodes:
		if is_instance_valid(node) and node.is_inside_tree():
			_retiring[node.get_instance_id()] = true


func _on_leaving(node: Node) -> void:
	if _retiring.erase(node.get_instance_id()) or _loading or not node.is_in_group("saved"):
		return
	var key := _key(node)
	if key.strip_edges().is_empty():
		return
	var value: Variant = node.snapshot()
	if not _json_safe(value, 2):
		push_warning("Ignoring departure of '%s': JSON cannot store its snapshot" % key)
		return
	_progress[key] = _copy(value)


func _restore_arrivals() -> void:
	var triggers: Array[Node] = []
	var arrivals := _arrivals
	_arrivals = []
	for node in arrivals:
		if not is_instance_valid(node) or not node.is_inside_tree() or not node.is_in_group("saved"):
			continue
		if node.is_in_group("player") or _key(node) == "player":
			_restore_arrival(node)
		else:
			triggers.append(node)
	for node in triggers:
		if is_instance_valid(node) and node.is_inside_tree():
			_restore_arrival(node)


func _has_save_methods(node: Node) -> bool:
	return node.has_method("save_key") and node.has_method("snapshot") and node.has_method("restore")


func _key(node: Node) -> String:
	var id: Variant = node.save_key()
	return String(id) if typeof(id) in [TYPE_STRING, TYPE_STRING_NAME] else ""


func _copy(value: Variant) -> Variant:
	return value.duplicate(true) if value is Dictionary or value is Array else value


func _restore_arrival(node: Node) -> void:
	if not node.is_in_group("saved") or node.is_queued_for_deletion():
		return
	var key := _key(node)
	if key.strip_edges().is_empty() or not _progress.has(key):
		return
	var value: Variant = _copy(_progress[key])
	if node.has_method("can_restore") and not node.can_restore(value):
		push_warning("Invalid stored state for %s" % key)
		return
	var before: Variant = _copy(node.snapshot())
	if not node.restore(value):
		node.restore(before)
		push_warning("Failed to restore %s" % key)


func _on_checkpoint(id: StringName, position: Vector3) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	checkpoint(id, position, player.global_rotation.y if player else 0.0)


func checkpoint(id: StringName, position: Vector3, yaw: float) -> void:
	if _loading or String(id).strip_edges().is_empty() or not position.is_finite() or not is_finite(yaw):
		return
	checkpoint_id = id
	checkpoint_position = position
	checkpoint_yaw = yaw
	_autosave()


func _autosave() -> void:
	if not _loading and not save_now():
		push_warning("Could not autosave to %s" % _path(0))


func new_game() -> void:
	if _loading:
		return
	_retire_world(get_tree().get_nodes_in_group("saved"))
	_progress.clear()
	flags.restore(Flags.new().snapshot())
	checkpoint_id = &""
	checkpoint_position = Vector3.ZERO
	checkpoint_yaw = 0.0
	var quests := get_node("/root/Quests")
	if quests.has_method("start"):
		quests.start()


func _path(slot: int) -> String:
	return folder.path_join("slot_%d.json" % slot)


func has_save(slot := 0) -> bool:
	if slot < 0:
		return false
	# The title screen can ask before the saved nodes exist.
	var path := _path(slot)
	var data := _read(path)
	if data.is_empty():
		data = _read(path + ".bak")
	return data.get("version", 0) == VERSION


func delete_slot(slot: int) -> bool:
	if _loading or slot < 0:
		return false
	var path := _path(slot)
	for suffix: String in [".tmp", ".bak", ""]:
		var file := path + suffix
		if FileAccess.file_exists(file) and DirAccess.remove_absolute(file) != OK:
			return false
	_recovered.erase(path)
	return true


# Dictionary insertion order is the restore order. Quests is an autoload
# and need not register itself in the saved group.
func _collect_participants(nodes: Dictionary[String, Node]) -> bool:
	var quests := get_node("/root/Quests")
	if quests.has_method("snapshot") and quests.has_method("restore"):
		nodes["quests"] = quests
	var triggers: Dictionary[String, Node] = {}
	for node in get_tree().get_nodes_in_group("saved"):
		if node == quests or node.is_queued_for_deletion():
			continue
		if not _has_save_methods(node):
			continue
		var key := _key(node)
		if key.strip_edges().is_empty():
			return false
		if nodes.has(key) or triggers.has(key):
			push_warning("Duplicate save key: %s" % key)
			return false
		if node.is_in_group("player") or key == "player":
			nodes[key] = node
		else:
			triggers[key] = node
	nodes.merge(triggers)
	return true


func _snapshot(nodes: Dictionary) -> Dictionary:
	var progress := _progress.duplicate()
	for key: String in nodes:
		progress[key] = nodes[key].snapshot()
	var p := checkpoint_position
	return {
		"version": VERSION,
		"checkpoint": {"id": String(checkpoint_id), "position": [p.x, p.y, p.z], "yaw": checkpoint_yaw},
		"flags": flags.snapshot(),
		"progress": progress,
	}


func save_now(slot := 0) -> bool:
	if _loading or slot < 0:
		return false
	var nodes: Dictionary[String, Node] = {}
	if not _collect_participants(nodes):
		return false
	var data := _snapshot(nodes)
	for key: String in data.progress:
		if not _json_safe(data.progress[key], 2):
			push_warning("Save key '%s' has a value JSON cannot store" % key)
			return false
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var path := _path(slot)
	var primary := _read(path)
	if not primary.is_empty() and primary.version != VERSION:
		return false
	var backup := _read(path + ".bak")
	if not backup.is_empty() and backup.version != VERSION:
		return false
	var temp := path + ".tmp"
	var bytes := JSON.stringify(data, "", true, true).to_utf8_buffer()
	# JSON numbers decode as floats. Validate what restore will receive.
	if not _can_restore(_decode(bytes, temp), nodes):
		return false
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	var written := file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK or FileAccess.get_file_as_bytes(temp) != bytes:
		return false
	# Never rotate a rejected primary over the backup we recovered from.
	if not primary.is_empty() and primary != _recovered.get(path, {}):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			return false
	if DirAccess.rename_absolute(temp, path) != OK:
		return false
	_recovered.erase(path)
	_progress = data.progress.duplicate(true)
	return true


# JSON.stringify silently stringifies objects and changes non-finite numbers.
func _json_safe(value: Variant, depth := 0) -> bool:
	if depth > 64:
		return false
	match typeof(value):
		TYPE_DICTIONARY:
			for key in value:
				if typeof(key) not in [TYPE_STRING, TYPE_STRING_NAME] or not _json_safe(value[key], depth + 1):
					return false
			return true
		TYPE_ARRAY:
			for item in value:
				if not _json_safe(item, depth + 1):
					return false
			return true
		TYPE_FLOAT:
			return is_finite(value)
		_:
			return typeof(value) in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING, TYPE_STRING_NAME]


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {}
	return _decode(file.get_buffer(file.get_length()), path)


func _decode(bytes: PackedByteArray, path: String) -> Dictionary:
	var contents := bytes.get_string_from_utf8()
	if contents.to_utf8_buffer() != bytes:
		return {}
	var json := JSON.new()
	if json.parse(contents) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	var version: Variant = data.get("version")
	if typeof(version) not in [TYPE_INT, TYPE_FLOAT]:
		return {}
	if version != VERSION:
		push_warning("Unsupported save version %s in %s (expected %d)" % [version, path, VERSION])
		# An incompatible save is neither a damaged file nor an empty slot.
		return {"version": version}
	if not Flags.new().restore(data.get("flags")) or not data.get("progress") is Dictionary:
		return {}
	var cp: Variant = data.get("checkpoint")
	if not cp is Dictionary or not cp.get("id") is String or not cp.get("position") is Array:
		return {}
	if cp.id != "" and cp.id.strip_edges().is_empty():
		return {}
	if cp.position.size() != 3 or not _json_safe(data):
		return {}
	for number in cp.position + [cp.get("yaw")]:
		if typeof(number) not in [TYPE_FLOAT, TYPE_INT]:
			return {}
	if not Vector3(cp.position[0], cp.position[1], cp.position[2]).is_finite():
		return {}
	return data


func load_slot(slot := 0) -> bool:
	if _loading or slot < 0:
		return false
	var nodes: Dictionary[String, Node] = {}
	if not _collect_participants(nodes):
		return false
	var path := _path(slot)
	var primary := _read(path)
	if not primary.is_empty() and primary.version != VERSION:
		return false
	# Participants can add new zones during restore. Only retire the old ones.
	var old_world := get_tree().get_nodes_in_group("saved")
	_loading = true
	var loaded := _try_load(primary, nodes)
	if loaded:
		_recovered.erase(path)
	else:
		loaded = _try_load(_read(path + ".bak"), nodes)
		if loaded:
			_recovered[path] = primary
	if loaded:
		_retire_world(old_world)
	_loading = false
	_restore_arrivals()
	return loaded


func _restore_world(data: Dictionary) -> void:
	flags.restore(data.flags)
	checkpoint_id = data.checkpoint.id
	var p: Array = data.checkpoint.position
	checkpoint_position = Vector3(p[0], p[1], p[2])
	checkpoint_yaw = data.checkpoint.yaw


func _can_restore(data: Dictionary, nodes: Dictionary) -> bool:
	if data.get("version", 0) != VERSION:
		return false
	# Quests is persistent. Player and zone nodes can come and go.
	if nodes.has("quests") and not data.progress.has("quests"):
		return false
	for key: String in nodes:
		if not data.progress.has(key):
			continue
		if nodes[key].has_method("can_restore") and not nodes[key].can_restore(data.progress[key]):
			push_warning("Save key '%s' rejected its stored value" % key)
			return false
	return true


func _try_load(data: Dictionary, nodes: Dictionary) -> bool:
	if not _can_restore(data, nodes):
		return false

	# Some participants expose only restore(). Keep independent snapshots
	# even if a node returns a reference to its own mutable state.
	var before := _snapshot(nodes).duplicate(true)
	_restore_world(data)
	var attempted: Array[String] = []
	for key: String in nodes:
		if not data.progress.has(key):
			continue
		attempted.append(key)
		if not nodes[key].restore(data.progress[key]):
			_restore_world(before)
			for previous in attempted:
				nodes[previous].restore(before.progress[previous])
			return false
	_progress = data.progress.duplicate(true)
	return true
