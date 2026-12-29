extends SceneTree


class Trigger extends Node:
	var key: String
	var active: bool

	func _init(id: String, initial: bool) -> void:
		key = id
		active = initial
		add_to_group("saved")

	func save_key() -> String:
		return key

	func snapshot() -> bool:
		return active

	func restore(value: Variant) -> bool:
		if not value is bool:
			return false
		active = value
		return true

	func refresh_pickup() -> void:
		if get_node("/root/Save").flags.contains("flower/picked"):
			queue_free()


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var save := root.get_node("Save")
	if args.is_empty():
		var id := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
		save.folder = "user://test_save_relaunch_" + id
		var passed := _run("write", id) and _run("read", id)
		save.delete_slot(0)
		DirAccess.remove_absolute(save.folder)
		if passed:
			print("OK save_relaunch 2")
		quit(0 if passed else 1)
		return

	save.folder = "user://test_save_relaunch_" + args[1]
	var gate_open := Trigger.new("gate_open", false)
	var flower_present := Trigger.new("flower_present", true)
	root.add_child(gate_open)
	root.add_child(flower_present)
	var ok := false
	if args[0] == "write":
		save.flags.record("gate/open")
		save.flags.record("flower/picked")
		gate_open.active = true
		flower_present.free()
		save.checkpoint(&"forest", Vector3(1, 2, 3), 1.5)
		ok = save.has_save()
	elif args[0] == "read":
		ok = (
			not save.flags.contains("flower/picked") and not gate_open.active and flower_present.active
			and save.load_slot() and save.flags.contains("gate/open") and gate_open.active
			and save.flags.contains("flower/picked")
			and save.checkpoint_id == &"forest" and save.checkpoint_position == Vector3(1, 2, 3)
			and save.checkpoint_yaw == 1.5
		)
		flower_present.refresh_pickup()
		await process_frame
		ok = ok and not is_instance_valid(flower_present)
	if ok:
		print("completed ", args[0])
	quit(0 if ok else 1)


func _run(mode: String, id: String) -> bool:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/test_save_relaunch.gd", "--", mode, id,
	], output, true)
	var lines := "\n".join(output)
	if code != 0 or "completed " + mode not in lines or "ERROR:" in lines or "SCRIPT ERROR" in lines:
		print("FAIL ", mode, " process ", code, "\n", lines)
		return false
	return true
