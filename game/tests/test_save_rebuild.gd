extends SceneTree
## Saved nodes leaving the tree. The world is rebuilt on every load and new game,
## so what the old world leaves behind must not reach the journey that follows.


class Zone extends Node:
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


func _stored(slot: int, key: String) -> Variant:
	var path: String = save.folder.path_join("slot_%d.json" % slot)
	return JSON.parse_string(FileAccess.get_file_as_string(path)).progress.get(key)


func _world(gate: Variant, camp: Variant) -> Dictionary:
	var world := Node.new()
	var made := {"world": world, "gate": Zone.new("gate", gate), "camp": Zone.new("camp", camp)}
	world.add_child(made.gate)
	world.add_child(made.camp)
	return made


func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	save.folder = "user://test_save_rebuild_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var only := OS.get_cmdline_user_args()
	for case: String in ["new_game_then_rebuild", "teardown_then_new_game", "queued_then_new_game",
			"load_then_rebuild", "teardown_then_load", "queued_then_load", "scene_change", "collected_item",
			"freed_while_arriving", "freed_by_restore", "reparent"]:
		if only.is_empty() or case in only:
			save.new_game()
			await call("_" + case)
	for slot in 3:
		save.delete_slot(slot)
	DirAccess.remove_absolute(save.folder)
	if not failures:
		print("OK save_rebuild ", checks)
	quit(1 if failures else 0)


func _played_world() -> Dictionary:
	var old := _world("closed", "cold")
	root.add_child(old.world)
	save.checkpoint(&"a", Vector3.ZERO, 0.0)
	old.gate.state = "open"
	old.camp.state = "lit"
	return old


func _check_fresh(label: String) -> void:
	var fresh := _world("closed", "cold")
	root.add_child(fresh.world)
	_check(fresh.gate.state == "closed" and fresh.camp.state == "cold", label + ": the new world starts clean",
		[fresh.gate.state, fresh.camp.state])
	save.save_now(1)
	_check(_stored(1, "gate") == "closed", label + ": and is saved clean", _stored(1, "gate"))
	fresh.world.free()


func _new_game_then_rebuild() -> void:
	var old := _played_world()
	save.new_game()
	old.world.free()
	_check_fresh("new_game_then_rebuild")


func _teardown_then_new_game() -> void:
	var old := _played_world()
	old.world.free()
	save.new_game()
	_check_fresh("teardown_then_new_game")


func _queued_then_new_game() -> void:
	var old := _played_world()
	old.world.queue_free()
	save.new_game()
	await process_frame
	await process_frame
	_check_fresh("queued_then_new_game")


# The save was made at the gate, before the camp was first visited.
func _save_before_camp() -> void:
	var gate := _add(Zone.new("gate", "saved"))
	save.save_now(2)
	gate.free()
	save.new_game()


func _check_loaded(label: String) -> void:
	var fresh := _world("closed", "cold")
	root.add_child(fresh.world)
	_check(fresh.gate.state == "saved", label + ": the gate as in the save", fresh.gate.state)
	_check(fresh.camp.state == "cold", label + ": the camp, not in the save, starts clean", fresh.camp.state)
	fresh.world.free()


func _load_then_rebuild() -> void:
	_save_before_camp()
	var old := _played_world()
	_check(save.load_slot(2), "load_then_rebuild: load")
	old.world.free()
	_check_loaded("load_then_rebuild")


func _teardown_then_load() -> void:
	_save_before_camp()
	var old := _played_world()
	old.world.free()
	_check(save.load_slot(2), "teardown_then_load: load")
	_check_loaded("teardown_then_load")


func _queued_then_load() -> void:
	_save_before_camp()
	var old := _played_world()
	old.world.queue_free()
	_check(save.load_slot(2), "queued_then_load: load")
	await process_frame
	await process_frame
	_check_loaded("queued_then_load")


# The engine's own scene change frees the old scene after the call.
func _scene_change() -> void:
	var old := _played_world()
	current_scene = old.world
	save.new_game()
	var empty := PackedScene.new()
	var blank := Node.new()
	empty.pack(blank)
	blank.free()
	change_scene_to_packed(empty)
	for i in 3:
		await process_frame
	_check(not is_instance_valid(old.gate), "scene_change: the old scene is gone")
	_check_fresh("scene_change")
	current_scene.free()


func _collected_item() -> void:
	var flower := _add(Zone.new("flower", "there"))
	save.save_now(1)
	flower.state = "taken"
	flower.queue_free()
	await process_frame
	await process_frame
	save.save_now(1)
	_check(_stored(1, "flower") == "taken", "collected_item: taken in the save", _stored(1, "flower"))


func _freed_while_arriving() -> void:
	var gate := _add(Zone.new("gate", "saved"))
	save.save_now(1)
	gate.free()
	var world := Node.new()
	var brief := Zone.new("brief", 1)
	var late := Zone.new("gate", "closed")
	world.add_child(brief)
	world.add_child(late)
	# Connected before Save connects, so it runs first.
	world.ready.connect(brief.free)
	root.add_child(world)
	_check(late.state == "saved", "freed_while_arriving: the others are still restored", late.state)
	world.free()


func _freed_by_restore() -> void:
	for id: String in ["first", "second", "third"]:
		_add(Zone.new(id, "saved"))
	save.save_now(1)
	for node in get_nodes_in_group("saved"):
		node.free()
	var world := Node.new()
	var made: Array[Zone] = []
	for id: String in ["first", "second", "third"]:
		made.append(Zone.new(id, "new"))
		world.add_child(made[-1])
	made[0].on_restore = made[1].free
	var third := made[2]
	root.add_child(world)
	_check(third.state == "saved", "freed_by_restore: the others are still restored", third.state)
	world.free()


func _reparent() -> void:
	var gate := _add(Zone.new("gate", {"open": false, "hits": 1}))
	save.save_now(1)
	gate.state.open = true
	var other := Node.new()
	root.add_child(other)
	gate.reparent(other)
	_check(gate.state.open and gate.state.hits == 1, "reparent: keeps its present state", gate.state)
	other.free()
