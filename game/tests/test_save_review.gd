extends SceneTree
## Review of the saves: zones that come and go, damaged files at every length,
## every point a write can stop at, and processes killed in the middle of saving.

const CHILDREN := 6
const CHILD_SECONDS := 20.0  # far beyond the moment the parent kills it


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


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _add(id: String, value: Variant) -> Zone:
	var zone := Zone.new(id, value)
	root.add_child(zone)
	return zone


func _path(slot := 0) -> String:
	return save.folder.path_join("slot_%d.json" % slot)


func _write(file_path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _bytes(file_path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(file_path)


func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "save_until_killed":
		_save_until_killed(args[1])
		return
	var base := "user://test_save_review_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	save.folder = base
	_test_zones()
	_test_newer_version()
	_test_values()
	_test_damaged_primary()
	_test_stopped_write()
	for slot in 3:
		save.delete_slot(slot)
	_check(DirAccess.remove_absolute(base) == OK, "only the slots' own files were in the folder")
	await _test_killed(base)
	if not failures:
		print("OK save_review ", checks)
	quit(1 if failures else 0)


func _test_zones() -> void:
	var a := _add("a", 1)
	_check(save.save_now(), "save with zone a")
	var b := _add("b", 2)
	_check(save.load_slot() and a.state == 1, "a zone that is new since the save does not block it")
	a.state = 5
	b.state = 6
	_check(save.save_now(), "save with both")
	b.free()
	_check(save.load_slot() and a.state == 5, "an absent zone does not send the load to the older backup")
	a.state = 7
	for i in 3:
		_check(save.save_now(), "save while b is away")
	b = _add("b", 0)
	_check(int(b.state) == 6, "b comes back as it was saved")
	a.free()
	b.free()


func _test_newer_version() -> void:
	save.new_game()
	_check(save.save_now(1) and save.save_now(1), "slot with a backup")
	var data: Dictionary = JSON.parse_string(_bytes(_path(1)).get_string_from_utf8())
	data.version = 2
	var newer := JSON.stringify(data).to_utf8_buffer()
	var backup := _bytes(_path(1) + ".bak")
	_write(_path(1), newer)
	_check(not save.has_save(1) and not save.load_slot(1) and not save.save_now(1), "newer version is refused")
	save.new_game()
	_check(not save.save_now(1), "also after a new game")
	_check(_bytes(_path(1)) == newer and _bytes(_path(1) + ".bak") == backup, "both files are untouched")
	_check(save.save_now(2), "another slot still works")
	_check(save.delete_slot(1) and save.save_now(1) and save.has_save(1), "deleting the slot frees it")


func _test_values() -> void:
	save.new_game()
	var zone := _add("values", {"count": 3, "ratio": 0.1, "name": "गजपुष्पी \"x\"\n", "none": null, "list": [true, 2]})
	var before: Dictionary = zone.state.duplicate(true)
	save.flags.record("ch2/गज")
	save.checkpoint(&"court", Vector3(1234.5678, -0.1, 1e-7), -3.14159)
	var position: Vector3 = save.checkpoint_position
	zone.state = {}
	save.new_game()
	_check(save.load_slot(), "load values")
	_check(JSON.stringify(zone.state) == JSON.stringify(JSON.parse_string(JSON.stringify(before))), "values survive")
	_check(save.checkpoint_position == position and save.checkpoint_yaw == -3.14159, "position and yaw are exact")
	_check(save.checkpoint_id is StringName and save.flags.contains("ch2/गज"), "checkpoint id and flags")
	zone.free()


# A write cut off at any byte must never be taken for a save.
func _test_damaged_primary() -> void:
	save.new_game()
	var zone := _add("z", "old")
	save.flags.record("fact")
	_check(save.save_now(), "older")
	zone.state = "new"
	_check(save.save_now(), "newer")
	var whole := _bytes(_path())
	var backup := _bytes(_path() + ".bak")
	var wrong := 0
	for length in whole.size():
		_write(_path(), whole.slice(0, length))
		zone.state = "live"
		if not save.load_slot() or zone.state != "old":
			wrong += 1
	_check(wrong == 0, "%d of %d cut-off files did not give the backup" % [wrong, whole.size()])
	_check(save.save_now() and _bytes(_path() + ".bak") == backup, "a cut-off file never replaces the backup")
	_write(_path(), whole.slice(0, 20))
	_write(_path() + ".bak", backup.slice(0, 20))
	zone.state = "live"
	_check(not save.has_save() and not save.load_slot(), "both damaged: refused")
	_check(zone.state == "live" and save.flags.contains("fact"), "both damaged: live progress stays")
	_check(save.save_now() and save.load_slot() and zone.state == "live", "both damaged: can save again")
	zone.free()


func _test_stopped_write() -> void:
	save.new_game()
	save.delete_slot(0)
	var zone := _add("z", 1)
	save.save_now()
	zone.state = 2
	save.save_now()
	zone.state = 3
	save.save_now(2)
	var files := {"old": _bytes(_path() + ".bak"), "now": _bytes(_path()), "next": _bytes(_path(2))}
	# [primary, backup, temporary, expected state]
	for stop: Array in [
		["now", "old", "cut", 2], ["now", "old", "next", 2], ["", "now", "next", 2], ["next", "now", "", 3],
	]:
		save.delete_slot(0)
		for i in 3:
			var name_: String = stop[i]
			if name_ != "":
				_write(_path() + ["", ".bak", ".tmp"][i], files["next"].slice(0, 30) if name_ == "cut" else files[name_])
		zone.state = 0
		_check(save.has_save() and save.load_slot() and int(zone.state) == stop[3], "stopped at %s" % [stop])
		_check(save.save_now() and save.load_slot() and int(zone.state) == stop[3], "goes on after %s" % [stop])
	zone.free()


# Ends by itself when the parent is gone, and leaves no files behind.
func _save_until_killed(folder: String) -> void:
	save.folder = folder
	var limit := Time.get_ticks_msec() + int(CHILD_SECONDS * 1000)
	var zone := _add("z", {"n": 0, "same": 0, "filler": "x".repeat(200_000)})
	while Time.get_ticks_msec() < limit:
		zone.state.n += 1
		zone.state.same = zone.state.n
		save.save_now()
	save.delete_slot(0)
	DirAccess.remove_absolute(folder)
	quit()


func _test_killed(base: String) -> void:
	var pids := []
	for i in CHILDREN:
		pids.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path",
			ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_save_review.gd",
			"--", "save_until_killed", base + "_%d" % i]))
	var zone := _add("z", {})
	for i in CHILDREN:
		save.folder = base + "_%d" % i
		var limit := Time.get_ticks_msec() + 20_000
		while not FileAccess.file_exists(_path() + ".bak") and Time.get_ticks_msec() < limit:
			await create_timer(0.02).timeout
		await create_timer(0.03 + 0.017 * i).timeout
		_check(OS.is_process_running(pids[i]) and OS.kill(pids[i]) == OK, "process %d was still saving" % i)
		zone.state = {}
		var loaded: bool = save.load_slot()
		_check(loaded and zone.state.get("n", 0) > 0 and zone.state.n == zone.state.same,
			"killed process %d leaves a whole save" % i)
		save.delete_slot(0)
		DirAccess.remove_absolute(save.folder)
	zone.free()
