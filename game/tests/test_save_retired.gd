extends SceneTree
## An old world that is still on its way out when the next journey begins.


class Zone extends Node:
	var key: String
	var state: Variant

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
		return true


var checks := 0
var failures := 0
var save: Node


func _check(ok: bool, label: String, seen: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, "  seen: ", seen)


func _add(zone: Zone, parent: Node = root) -> Zone:
	parent.add_child(zone)
	return zone


func _stored(key: String, slot := 0) -> Variant:
	var path: String = save.folder.path_join("slot_%d.json" % slot)
	return JSON.parse_string(FileAccess.get_file_as_string(path)).progress.get(key)


func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	save.folder = "user://test_save_retired_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var only := OS.get_cmdline_user_args()
	for case: String in ["load_after_queue", "two_loads", "failed_load"]:
		if only.is_empty() or case in only:
			save.new_game()
			await call("_" + case)
	for slot in 3:
		save.delete_slot(slot)
	DirAccess.remove_absolute(save.folder)
	if not failures:
		print("OK save_retired ", checks)
	quit(1 if failures else 0)


func _save_gate(slot := 1) -> void:
	var gate := _add(Zone.new("gate", "saved"))
	save.save_now(slot)
	gate.free()
	save.new_game()


# Old world queued, save loaded, new world built in the same frame.
func _load_after_queue() -> void:
	_save_gate()
	var old := _add(Zone.new("gate", "old"))
	old.queue_free()
	_check(save.load_slot(1), "load_after_queue: load")
	var gate := _add(Zone.new("gate", "closed"))
	await process_frame
	await process_frame
	_check(gate.state == "saved" and not is_instance_valid(old), "load_after_queue: the new gate is restored", gate.state)
	gate.state = "open"
	gate.free()
	save.checkpoint(&"b", Vector3.ZERO, 0.0)
	_check(_stored("gate") == "open", "load_after_queue: the zone as it was left", _stored("gate"))


# A second load before the first old world is gone.
func _two_loads() -> void:
	_save_gate(1)
	save.save_now(2)
	var old := _add(Zone.new("camp", "old"))
	save.load_slot(1)
	save.load_slot(2)
	old.free()
	var camp := _add(Zone.new("camp", "cold"))
	_check(camp.state == "cold", "two_loads: nothing of the old world is left", camp.state)
	camp.free()


# A load that fails after a new game must not wake the world that is on its way out.
func _failed_load() -> void:
	var old := _add(Zone.new("camp", "old"))
	save.new_game()
	save.delete_slot(2)
	_check(not save.load_slot(2), "failed_load: refused")
	old.free()
	var camp := _add(Zone.new("camp", "cold"))
	_check(camp.state == "cold", "failed_load: nothing of the old world is left", camp.state)
	camp.free()
