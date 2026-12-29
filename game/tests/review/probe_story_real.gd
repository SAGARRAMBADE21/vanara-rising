extends "res://tests/test_places_flow.gd"
## Review probe: the whole story twice (second time with a save and load in every step) on the real land, with the
## real spawner, Places, Quests and Save. The enemies and cinematics are the author's stand-ins.

var spawner: Node3D
var starts := {}
var patrols := ["snow_patrol", "west_patrol", "ridge_patrol"]


func set_stage() -> void:
	super.set_stage()
	events.encounter_started.connect(func(id: StringName) -> void:
		starts[id] = starts.get(id, 0) + 1
		var step: Dictionary = quests.current()
		check(String(id) in patrols or (step.type == "clear" and step.target == String(id)), "%s starts in step %s" % [id, step.get("id")]))
	events.encounter_cleared.connect(func(id: StringName) -> void: _note("cleared", id))


func build(at: Vector3) -> void:
	if spawner:
		spawner.free()
	super.build(at)
	spawner = load("res://actors/enemies/encounter_spawner.gd").new()
	spawner.enemy_scene = load("res://tests/fixtures/enemy_spawner/enemy.tscn")
	root.add_child(spawner)


func _unit(step: Dictionary) -> void:
	if step.type != "clear":
		await super._unit(step)
		return
	close_dialogue()
	var before := times("cleared/" + step.target)
	await go(places.marker_position(StringName(step.marker)))
	for i in 400:
		if times("cleared/" + step.target) > before:
			break
		for foe in spawner.get_children():
			if foe.has_signal(&"out_of_fight") and not foe.is_queued_for_deletion() and not foe.has_meta("beaten"):
				foe.set_meta("beaten", true)
				if foe.kind == &"vali":
					events.story_event.emit(&"vali_arrow")
				foe.finish()
		await physics_frame
		close_dialogue()
	check(times("cleared/" + step.target) == before + 1, "%s is cleared once by its fight" % step.target)
	await ticks(3)
	close_dialogue()


func _check_counts() -> void:
	super._check_counts()
	print("starts after the first run ", starts)


func finish(_title: String) -> void:
	print("starts at the end ", starts)
	super.finish("probe_story_real")
