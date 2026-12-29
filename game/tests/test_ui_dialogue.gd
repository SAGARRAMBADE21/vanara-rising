extends SceneTree

var checks := 0
var failed := false


class FakeDialogue extends Node:
	signal line_shown(speaker: StringName, text: String, mood: StringName)
	signal closed(id: StringName)
	var advances := 0

	func advance() -> void:
		advances += 1
		if advances == 1:
			line_shown.emit(&"rama", "Welcome.", &"calm")
		else:
			closed.emit(&"ch1_wake")


func _initialize() -> void:
	await process_frame
	var scene := load("res://ui/dialogue_view.tscn")
	var original := root.get_node("Dialogue")
	original.name = "OriginalDialogue"
	var absent: CanvasLayer = scene.instantiate()
	root.add_child(absent)
	_check(not absent.visible and not absent.is_processing_input(), "absent service")
	absent.free()
	var settings := root.get_node("Settings")
	var previous: bool = settings.get_value("reduced_motion")
	# Avoid writing user settings during the test.
	settings.get("_values")["reduced_motion"] = false
	var fake := FakeDialogue.new()
	fake.name = "Dialogue"
	root.add_child(fake)
	var view: Variant = scene.instantiate()
	root.add_child(view)
	var hud: Variant = load("res://ui/hud.tscn").instantiate()
	root.add_child(hud)
	_check(hud.layer < view.layer and view.layer < 10, "dialogue between HUD and menus")
	var events := root.get_node("Events")
	events.interact_focus.emit(&"offering", "Offer water")
	fake.line_shown.emit(&"hanuman", "The river at dawn.", &"calm")
	events.quest_step_changed.emit(&"ch1_river", &"pray", "Offer water to the rising sun")
	hud._process(8.0)
	_check(not hud.objective.is_visible_in_tree() and not hud.prompt.is_visible_in_tree(),
			"letterbox hides prompt and objective")
	_check(view.visible and view.get_node("%Speaker").text == "Hanuman", "speaker")
	_check(view.get_node("Top").is_visible_in_tree() and view.get_node("Bottom").is_visible_in_tree(),
			"letterbox")
	_check(view.line.visible_characters == 0, "starts hidden")
	view._process(0.1)
	_check(view.line.visible_characters == 3, "partial line")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	root.push_input(pad)
	_check(view.line.visible_characters == -1 and fake.advances == 0, "pad jump reveals only")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click)
	_check(fake.advances == 1 and view.line.text == "Welcome.", "mouse advances")
	_check(view.line.visible_characters == 0 and view.is_processing(), "new line resets")
	view._process(1.0)
	_check(view.line.visible_characters == -1 and not view.is_processing(), "fully written")
	var interact := InputEventAction.new()
	interact.action = &"interact"
	interact.pressed = true
	root.push_input(interact)
	_check(not view.visible and not view.is_processing_input() and fake.advances == 2, "closed")
	hud._process(6.0)
	_check(hud.prompt.is_visible_in_tree() and hud.objective.is_visible_in_tree()
			and hud.objective.modulate.a == 1, "six visible seconds after conversation")
	root.push_input(interact)
	_check(fake.advances == 2, "no input after close")
	fake.line_shown.emit(&"narrator", "Dawn", &"calm")
	settings.get("_values")["reduced_motion"] = true
	settings.changed.emit("reduced_motion")
	_check(view.line.visible_characters == -1, "motion setting applied mid-line")
	fake.line_shown.emit(&"rama", "Welcome", &"calm")
	_check(not view.is_processing() and view.line.visible_characters == -1, "reduced motion")
	settings.get("_values")["reduced_motion"] = previous
	view.free()
	hud.free()
	fake.free()
	original.name = "Dialogue"
	if not failed:
		print("OK ui_dialogue ", checks)
	quit(int(failed))


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ", what)
		failed = true
