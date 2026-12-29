extends SceneTree


class Participant extends Node3D:
	var key: String
	var state := {"count": 0}
	var restores: Array

	func _init(id: String, log: Array) -> void:
		key = id
		restores = log

	func save_key() -> String:
		return key

	func snapshot() -> Dictionary:
		return state

	func restore(value: Variant) -> bool:
		var save := get_node("/root/Save")
		restores.append([key, save.flags.contains("gate/open")])
		# Deliberately mutate before rejecting to exercise rollback.
		state.count = value.count
		return state.count >= 0


class QuestStub extends Participant:
	func can_restore(value: Variant) -> bool:
		return value is Dictionary and value.get("count", -1) >= 0

	func start() -> void:
		state.count = 0


var checks := 0
var failures := 0
var save: Node
var events: Node
var quests: QuestStub
var player: Participant
var trigger: Participant
var log: Array = []
var recorded: Array[String] = []
var path: String


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _initialize() -> void:
	await process_frame
	events = root.get_node("Events")
	save = root.get_node("Save")
	save.folder = "user://test_save_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	path = save.folder.path_join("slot_0.json")
	events.flag_recorded.connect(func(key: String) -> void: recorded.append(key))

	var original := root.get_node("Quests")
	original.name = "OriginalQuests"
	quests = QuestStub.new("quests", log)
	quests.name = "Quests"
	root.add_child(quests)
	_check(save.save_now(2) and save.load_slot(2), "before checkpoint or scene")
	_check(save.delete_slot(2), "remove empty world")
	log.clear()
	trigger = Participant.new("gate", log)
	player = Participant.new("hero", log)
	for node: Participant in [trigger, player]:
		root.add_child(node)
		node.add_to_group("saved")
	player.add_to_group("player")

	_test_autosaves()
	_test_rejections()
	_test_interruption()

	quests.free()
	original.name = "Quests"
	_check(save.delete_slot(0) and save.delete_slot(1), "delete all revisions")
	_check(not save.has_save() and not save.load_slot(), "deleted slot unavailable")
	_check(DirAccess.remove_absolute(save.folder) == OK, "no leftover files")
	if not failures:
		print("OK save_service ", checks)
	quit(1 if failures else 0)


func _test_autosaves() -> void:
	_check(not save.has_save() and not save.load_slot(), "empty slot")
	_check(save.flags.record("gate/open"), "record fact")
	_check(not save.flags.record("gate/open") and not save.flags.record("   "), "reject repeat and blank")
	_check(recorded == ["gate/open"], "one flag event")
	quests.state.count = 2
	player.state.count = 3
	trigger.state.count = 4
	player.rotation.y = 0.75
	events.checkpoint_reached.emit(&"courtyard", Vector3(2.5, -1, 3))
	_check(save.has_save() and FileAccess.file_exists(path), "checkpoint autosaves to slot zero")
	_check(save.save_now(1), "second slot")
	quests.state.count = 5
	events.chapter_completed.emit(&"ch1_river")
	_check(FileAccess.file_exists(path + ".bak"), "chapter autosave rotates")

	save.new_game()
	_check(save.checkpoint_id == &"" and not save.flags.contains("gate/open"), "fresh world")
	_check(quests.state.count == 0, "fresh quests")
	trigger.state.count = 8
	player.state.count = 7
	_check(save.load_slot(), "load chapter")
	_check(log == [["quests", true], ["hero", true], ["gate", true]], "facts, quests, player, triggers")
	_check(quests.state.count == 5 and player.state.count == 3 and trigger.state.count == 4, "progress")
	_check(save.checkpoint_id == &"courtyard" and save.checkpoint_position == Vector3(2.5, -1, 3), "checkpoint")
	_check(is_equal_approx(save.checkpoint_yaw, 0.75), "player yaw")
	_check(save.load_slot(1) and quests.state.count == 2, "independent slot")
	_check(recorded == ["gate/open"], "loading facts emits no new event")


func _write(file_path: String, contents: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()


func _test_rejections() -> void:
	var other: String = save.folder.path_join("slot_1.json")
	var valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(other))
	save.new_game()
	save.flags.record("live")
	save.checkpoint(&"live", Vector3.UP, -0.75)
	quests.state.count = 11
	player.state.count = 12
	trigger.state.count = 13
	log.clear()

	for bad: String in ["{", "[]", "null"]:
		_write(other, bad)
		_check(not save.load_slot(1), "reject malformed " + bad)
	for patch: Dictionary in [
		{"version": 2}, {"version": true}, {"flags": {"version": 1, "facts": ["x", "x"]}},
		{"checkpoint": {"id": "bad", "position": [1, "2", 3], "yaw": 1}},
		{"checkpoint": {"id": "bad", "position": [], "yaw": 1}},
		{"progress": []}, {"progress": {}},
	]:
		_write(other, JSON.stringify(valid.merged(patch, true)))
		_check(not save.load_slot(1), "reject invalid field " + str(patch))
	var invalid := valid.duplicate(true)
	invalid.progress.quests.count = -1
	_write(other, JSON.stringify(invalid))
	_check(not save.load_slot(1) and log.is_empty(), "preflight before changing any participant")

	valid.progress.gate.count = -1
	_write(other, JSON.stringify(valid))
	_check(not save.load_slot(1), "last participant rejects")
	_check(quests.state.count == 11 and player.state.count == 12 and trigger.state.count == 13, "rollback")
	_check(save.flags.contains("live") and not save.flags.contains("gate/open"), "rollback facts")
	_check(save.checkpoint_id == &"live" and save.checkpoint_yaw == -0.75, "rollback checkpoint")
	_check(not save.save_now(-1) and not save.delete_slot(-1), "reject negative slot")
	var old := FileAccess.get_file_as_bytes(path)
	quests.state.count = -1
	_check(not save.save_now() and FileAccess.get_file_as_bytes(path) == old, "refuse invalid quest snapshot")
	quests.state.count = 11
	trigger.state.count = INF
	_check(not save.save_now() and FileAccess.get_file_as_bytes(path) == old, "reject non-finite snapshot")
	trigger.state.count = 13
	trigger.key = player.key
	_check(not save.save_now() and FileAccess.get_file_as_bytes(path) == old, "reject duplicate save key")
	trigger.key = "gate"


func _test_interruption() -> void:
	var backup := path + ".bak"
	var temp := path + ".tmp"
	_write(temp, "{")
	_check(save.load_slot() and save.checkpoint_id == &"live", "partial temporary ignored")
	_check(DirAccess.rename_absolute(path, backup) == OK, "simulate stop after rotation")
	_check(save.has_save() and save.load_slot(), "backup alone")
	_check(save.checkpoint_id == &"live", "checkpoint from backup")
	save.checkpoint(&"newer", Vector3.DOWN, 0.25)
	var last_good := FileAccess.get_file_as_bytes(backup)
	_write(path, "{")
	_check(save.load_slot() and save.checkpoint_id == &"live", "corrupt primary fallback")
	_check(save.save_now() and FileAccess.get_file_as_bytes(backup) == last_good, "preserve good backup")
	var bad: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	bad.progress.gate.count = -1
	_write(path, JSON.stringify(bad))
	_check(save.load_slot() and trigger.state.count == 4, "participant rejection fallback")
	_check(save.save_now() and FileAccess.get_file_as_bytes(backup) == last_good, "preserve after rejection")
	bad.version = 3
	bad.progress.gate.count = 5
	_write(path, JSON.stringify(bad))
	_check(save.load_slot() and trigger.state.count == 4, "unsupported primary falls back")
	_check(save.save_now(), "replace unsupported primary after recovery")
	_check(DirAccess.make_dir_absolute(temp) == OK, "block temporary file")
	_check(not save.save_now() and save.load_slot(), "failed write keeps previous save")
	_check(DirAccess.remove_absolute(temp) == OK, "unblock temporary file")
	_write(temp, "{")
