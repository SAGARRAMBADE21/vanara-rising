extends SceneTree
## Wrong behaviour found in the review of the saves. Each case stands alone.


class Zone extends Node3D:
	var key: String
	var state: Variant
	var on_restore: Callable

	func _init(id: String, value: Variant) -> void:
		key = id
		state = value
		add_to_group("saved")

	func save_key() -> String:
		return key

	func snapshot() -> Variant:
		return state

	func restore(value: Variant) -> bool:
		state = value
		if on_restore.is_valid():
			on_restore.call()
		return true


class WholeNumber extends Zone:
	func can_restore(value: Variant) -> bool:
		return value is int


var checks := 0
var failures := 0
var save: Node


func _check(ok: bool, label: String, seen: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, "  seen: ", seen)


func _add(zone: Zone) -> Zone:
	root.add_child(zone)
	return zone


func _stored(slot: int, key: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(_path(slot))).progress.get(key)


func _path(slot: int) -> String:
	return save.folder.path_join("slot_%d.json" % slot)


func _write(file_path: String, contents: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()


func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	save.folder = "user://test_save_faults_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var only := OS.get_cmdline_user_args()
	for case: String in ["left_zone", "first_zone", "newer_backup", "older_slot", "detached_zone", "re_added_zone",
			"zone_added_during_load", "arrival_order", "new_game_live_zone", "unloadable_save"]:
		if only.is_empty() or case in only:
			save.new_game()
			call("_" + case)
	for slot in 3:
		save.delete_slot(slot)
	DirAccess.remove_absolute(save.folder)
	if not failures:
		print("OK save_faults ", checks)
	quit(1 if failures else 0)


# A zone changes, unloads, and only then the next checkpoint saves.
func _left_zone() -> void:
	var forest := _add(Zone.new("forest", "closed"))
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	forest.state = "open"
	save.flags.record("forest/open")
	forest.free()
	save.checkpoint(&"b", Vector3.ZERO, 0.0)
	_check(_stored(0, "forest") == "open", "left_zone: the save has the state the zone was left in", _stored(0, "forest"))
	forest = _add(Zone.new("forest", "closed"))
	_check(forest.state == "open", "left_zone: coming back finds it as it was left", forest.state)
	forest.free()


# The same before the first save of a journey.
func _first_zone() -> void:
	var river := _add(Zone.new("river", "closed"))
	river.state = "open"
	river.free()
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	_check(_stored(0, "river") == "open", "first_zone: a zone left before the first save is kept", _stored(0, "river"))


# A newer game stopped between its two renames, so only its .bak is there.
func _newer_backup() -> void:
	save.delete_slot(1)
	var backup := _path(1) + ".bak"
	var newer := '{"version": 2, "future": true}'
	_write(backup, newer)
	save.save_now(1)
	save.save_now(1)
	var seen := FileAccess.get_file_as_string(backup) if FileAccess.file_exists(backup) else "gone"
	_check(seen == newer, "newer_backup: a backup from a newer version is not overwritten", seen.left(60))
	save.delete_slot(1)


# Load a save made before the live zone was first visited.
func _older_slot() -> void:
	_check(save.save_now(1), "older_slot: save before the forest")
	var forest := _add(Zone.new("forest", "closed"))
	forest.state = "open"
	_check(save.load_slot(1), "older_slot: load")
	_check(forest.state != "open", "older_slot: state from after the save is not carried back", forest.state)
	save.save_now(1)
	_check(_stored(1, "forest") != "open", "older_slot: and is not written into the old journey", _stored(1, "forest"))
	forest.free()


# The world keeps a zone out of the tree instead of freeing it.
func _detached_zone() -> void:
	var forest := _add(Zone.new("forest", "saved"))
	save.save_now(1)
	forest.state = "later"
	root.remove_child(forest)
	_check(save.load_slot(1), "detached_zone: load")
	root.add_child(forest)
	_check(forest.state == "saved", "detached_zone: gets the loaded state on return", forest.state)
	forest.free()


# The engine reports an ERROR here, which the test runner counts as a failure.
func _re_added_zone() -> void:
	var forest := _add(Zone.new("forest", "saved"))
	save.save_now(1)
	for i in 2:
		root.remove_child(forest)
		root.add_child(forest)
	var links := forest.ready.get_connections().size()
	_check(links == 0, "re_added_zone: no restore is left waiting on a ready signal that will not come", links)
	forest.free()


# A participant brings another zone in while it is being restored.
func _zone_added_during_load() -> void:
	var host := _add(Zone.new("host", "h"))
	var guest := _add(Zone.new("guest", "stored"))
	save.save_now(1)
	guest.free()
	save.new_game()
	var late := Zone.new("guest", "initial")
	host.on_restore = func() -> void: root.add_child(late)
	_check(save.load_slot(1), "zone_added_during_load: load")
	_check(late.state == "stored", "zone_added_during_load: gets its stored state", late.state)
	save.save_now(1)
	_check(_stored(1, "guest") == "stored", "zone_added_during_load: the next save keeps it", _stored(1, "guest"))
	host.free()
	late.free()


# Continue on the title screen loads first, then the world is built.
func _arrival_order() -> void:
	var order: Array[String] = []
	var world := Node3D.new()
	for id: String in ["gate", "player"]:
		_add(Zone.new(id, 1))
	save.save_now(1)
	for id: String in ["gate", "player"]:
		get_nodes_in_group("saved").filter(func(n: Node) -> bool: return n.save_key() == id)[0].free()
	_check(save.load_slot(1), "arrival_order: load")
	for id: String in ["gate", "player"]:
		var zone := Zone.new(id, 0)
		zone.on_restore = func() -> void: order.append(id)
		if id == "player":
			zone.add_to_group("player")
		world.add_child(zone)
	root.add_child(world)
	_check(order == ["player", "gate"], "arrival_order: the player before the triggers", order)
	world.free()


# New journey while the old world is still in the tree.
func _new_game_live_zone() -> void:
	var gate := _add(Zone.new("gate", "closed"))
	gate.state = "open"
	save.new_game()
	save.save_now(1)
	_check(_stored(1, "gate") != "open", "new_game_live_zone: old state stays out of the new journey", _stored(1, "gate"))
	gate.free()


# save_now checks the values in memory, not what JSON gives back.
func _unloadable_save() -> void:
	save.delete_slot(1)
	var zone := _add(WholeNumber.new("whole", 3))
	var saved: bool = save.save_now(1)
	_check(not saved or save.load_slot(1), "unloadable_save: a save reported as good can be loaded")
	zone.free()
