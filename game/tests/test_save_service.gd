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
	_test_zone_changes()
	_test_invalid_text()
	_test_departures()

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
	trigger.state.count = Vector3.ONE
	events.chapter_completed.emit(&"ch1_river")
	_check(FileAccess.get_file_as_bytes(path) == old, "invalid autosave leaves prior file intact")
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
	var newer := FileAccess.get_file_as_bytes(path)
	_check(not save.has_save() and not save.load_slot(), "never roll a future slot back to an older version")
	_check(not save.save_now() and FileAccess.get_file_as_bytes(path) == newer, "protect newer version")
	_check(FileAccess.get_file_as_bytes(backup) == last_good, "future version leaves backup untouched")
	_write(path, FileAccess.get_file_as_string(backup))
	_check(DirAccess.make_dir_absolute(temp) == OK, "block temporary file")
	_check(not save.save_now() and save.load_slot(), "failed write keeps previous save")
	_check(DirAccess.remove_absolute(temp) == OK, "unblock temporary file")
	_write(temp, "{")


func _test_zone_changes() -> void:
	var primary: String = save.folder.path_join("slot_3.json")
	save.new_game()
	trigger.state.count = 27
	quests.state.count = 10
	_check(save.save_now(3), "older progress without forest")
	var forest := Participant.new("forest", log)
	forest.add_to_group("saved")
	root.add_child(forest)
	forest.state.count = 6
	quests.state.count = 20
	_check(save.save_now(3) and save.save_now(4), "newer progress with forest")
	var latest := FileAccess.get_file_as_bytes(primary)
	forest.free()
	save.new_game()
	_check(save.load_slot(4) and quests.state.count == 20, "load when a saved zone is absent")
	quests.state.count = 0
	_check(save.load_slot(3) and quests.state.count == 20, "zone change must not select older backup")
	_check(save.save_now(3), "save while forest absent")
	_check(FileAccess.get_file_as_bytes(primary + ".bak") == latest, "rotate latest valid primary")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(primary))
	_check(data.progress.get("forest", {}).get("count") == 6, "retain absent zone across another save")
	forest = Participant.new("forest", log)
	forest.add_to_group("saved")
	root.add_child(forest)
	_check(forest.state.count == 6, "restore saved zone on return")
	forest.free()
	data.progress.forest.count = -1
	_write(primary, JSON.stringify(data))
	_check(save.load_slot(3), "load current zone while another is absent")
	forest = Participant.new("forest", log)
	forest.add_to_group("saved")
	root.add_child(forest)
	_check(forest.state.count == 0, "rejected late restore keeps the zone's initial state")
	forest.free()
	save.new_game()
	_check(save.save_now(3), "save fresh journey")
	data = JSON.parse_string(FileAccess.get_file_as_string(primary))
	_check(not data.progress.has("forest"), "fresh journey clears absent zone state")
	var new_zone := Participant.new("new_zone", log)
	new_zone.add_to_group("saved")
	root.add_child(new_zone)
	new_zone.state.count = 31
	_check(save.load_slot(3) and new_zone.state.count == 31, "ignore new node with no stored state")
	new_zone.free()
	_check(save.delete_slot(3) and save.delete_slot(4), "delete zone slots")


func _test_invalid_text() -> void:
	var primary: String = save.folder.path_join("slot_5.json")
	save.new_game()
	_check(save.save_now(5), "backup before text damage")
	save.flags.record("forest/open")
	_check(save.save_now(5), "primary before text damage")
	var bytes := FileAccess.get_file_as_bytes(primary)
	var index := bytes.get_string_from_utf8().find("forest/open")
	_check(index >= 0, "locate text value")
	bytes[index] = 0xff
	var file := FileAccess.open(primary, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	_check(save.load_slot(5) and not save.flags.contains("forest/open"), "invalid UTF-8 uses backup")
	_check(save.delete_slot(5), "delete text damage slot")


func _test_departures() -> void:
	var primary: String = save.folder.path_join("slot_6.json")
	save.new_game()
	var zone := Participant.new("forest", log)
	zone.add_to_group("saved")
	root.add_child(zone)
	zone.state.count = 7
	_check(not save.load_slot(6), "missing slot rejects load")
	zone.state.count = 8
	zone.free()
	_check(save.save_now(6), "save after rejected load")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(primary))
	_check(data.progress.get("forest", {}).get("count") == 8, "failed load keeps departing zone")

	zone = Participant.new("forest", log)
	zone.add_to_group("saved")
	root.add_child(zone)
	zone.state.count = Vector3.ONE
	zone.free()
	save.flags.record("after/forest")
	_check(save.save_now(6), "unrepresentable departing zone does not block saving")
	data = JSON.parse_string(FileAccess.get_file_as_string(primary))
	_check(data.progress.get("forest", {}).get("count") == 8, "keep last good departure")
	_check("after/forest" in data.flags.facts, "new progress survives bad departure")
	_check(save.delete_slot(6), "delete departure slot")
