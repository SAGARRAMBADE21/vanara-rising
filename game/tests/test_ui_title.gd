extends SceneTree

var checks := 0
var failed := 0


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failed += 1
		print("FAIL ", what)


func finish(title: String) -> void:
	if not failed:
		print("OK %s %d" % [title, checks])
	quit(1 if failed else 0)


## Presses and lets go of a key or a pad button, the way a player would.
func tap(code: int, pad := false) -> void:
	for down: bool in [true, false]:
		var event: InputEvent
		if pad:
			event = InputEventJoypadButton.new()
			event.button_index = code
		else:
			event = InputEventKey.new()
			event.physical_keycode = code
			event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


func fake(service: String, source: String) -> Node:
	root.get_node(service).free()
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	var node := Node.new()
	node.name = service
	node.set_script(script)
	root.add_child(node)
	return node


## Settings for this run only: the defaults, and nothing written over the player's own file.
## The node stays the same, because scripts hold on to the autoload.
func own_settings() -> Node:
	var script := GDScript.new()
	script.source_code = "extends \"res://core/settings.gd\"\nfunc _store() -> void: pass"
	script.reload()
	var settings := root.get_node("Settings")
	settings.set_script(script)
	settings.register_actions()
	return settings


## Everything readable lies on the screen and is not cut off.
func check_fits(top: Node) -> void:
	for node: Control in top.find_children("*", "Control", true, false):
		if (node is Label or node is BaseButton) and node.is_visible_in_tree():
			var inside := false
			var above := node.get_parent()
			while above is Control and not inside:
				inside = above is ScrollContainer
				above = above.get_parent()
			var seen := root.get_visible_rect().grow(0.5)
			var rect := node.get_global_rect()
			check(rect.position.x >= seen.position.x and rect.end.x <= seen.end.x, "%s fits across" % node.name)
			check(inside or (rect.position.y >= seen.position.y and rect.end.y <= seen.end.y), "%s fits down" % node.name)


func _initialize() -> void:
	root.size = Vector2i(1920, 1080)
	await process_frame
	own_settings()
	var seen: Array[String] = []

	# The real service, in a folder of its own.
	var folder := DirAccess.create_temp("ui_title")  # gone when the test ends
	var save := root.get_node("Save")
	save.folder = folder.get_current_dir()
	var title: Node = await show_title(seen)
	check(not title.get_node("%Continue").visible, "no Continue in an empty folder")
	title.free()
	check(save.save_now(), "a save is written")
	title = await show_title(seen)
	check(title.get_node("%Continue").visible, "Continue once there is one")
	check(root.gui_get_focus_owner() == title.get_node("%Continue"), "and it has the focus")
	title.free()
	FileAccess.open(folder.get_current_dir().path_join("slot_0.json"), FileAccess.WRITE).store_string("{ broken")
	title = await show_title(seen)
	check(not title.get_node("%Continue").visible, "no Continue for a save that cannot be read")
	title.free()

	# A service that cannot answer: no Continue.
	fake("Save", "extends Node")
	title = await show_title(seen)
	check(not title.get_node("%Continue").visible, "no Continue when Save cannot answer")
	check(root.gui_get_focus_owner() == title.get_node("%New"), "New journey has the focus")
	check_fits(title)
	await tap(KEY_ENTER)
	check(seen == ["new"], "Enter starts a new journey at once: %s" % [seen])
	title.free()

	fake("Save", "extends Node\nfunc has_save(slot := 0) -> bool: return slot == 0")
	seen.clear()
	title = await show_title(seen)
	check(title.get_node("%Continue").visible, "Continue with a save")
	check(root.gui_get_focus_owner() == title.get_node("%Continue"), "Continue has the focus")
	check_fits(title)
	await tap(JOY_BUTTON_A, true)
	check(seen == ["continue"], "pad A continues: %s" % [seen])

	# With a save a new journey asks first.
	seen.clear()
	var new_button: Button = title.get_node("%New")
	await tap(JOY_BUTTON_DPAD_DOWN, true)
	check(root.gui_get_focus_owner() == new_button, "the pad moves down")
	await tap(KEY_ENTER)
	check(seen.is_empty(), "the first press only asks")
	check(new_button.text.contains("Replace"), "and says so")
	await tap(KEY_DOWN)
	check(new_button.text == "New journey", "moving away takes it back")
	await tap(KEY_UP)
	await tap(KEY_ENTER)
	check(seen.is_empty(), "it asks again")
	await tap(KEY_ENTER)
	check(seen == ["new"], "the second press starts")

	var options: Button = title.get_node("%Options")
	options.grab_focus()
	await tap(KEY_ENTER)
	check(title.page != null and not title.get_node("%Menu").visible, "Options opens over the menu")
	await tap(JOY_BUTTON_B, true)
	check(title.page == null and title.get_node("%Menu").visible, "pad B closes it")
	check(root.gui_get_focus_owner() == options, "the focus is back on Options")
	check(title.get_node("%Leave").pressed.is_connected(quit), "Leave quits")
	finish("ui_title")


func show_title(seen: Array[String]) -> Node:
	var title: Node = load("res://ui/title.tscn").instantiate()
	title.new_game.connect(func() -> void: seen.append("new"))
	title.continue_game.connect(func() -> void: seen.append("continue"))
	root.add_child(title)
	await process_frame
	await process_frame
	return title
