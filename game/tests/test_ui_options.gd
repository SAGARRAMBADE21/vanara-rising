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
	var saved := FileAccess.get_file_as_string("user://settings.json") if FileAccess.file_exists("user://settings.json") else ""
	var settings := own_settings()
	var defaults: Dictionary = settings.DEFAULTS
	var closed := [0]
	var options: Control = load("res://ui/options.tscn").instantiate()
	options.closed.connect(func() -> void: closed[0] += 1)
	root.add_child(options)
	await process_frame
	await process_frame
	check_fits(options)
	check(options._controls.keys() == defaults.keys(), "every setting has a row")
	check(root.gui_get_focus_owner() == options._controls["reduced_flash"], "the first setting has the focus")
	check(settings._values == defaults, "showing the page changes nothing")

	# The keyboard reaches every control, and moving the focus scrolls it into view.
	var reached := {}
	for i in 80:
		var at := root.gui_get_focus_owner()
		reached[at] = true
		var view: Rect2 = options.get_node("%Scroll").get_global_rect()
		if options.get_node("%Rows").is_ancestor_of(at):
			check(view.encloses(at.get_global_rect().grow(3.0)), "%s and its focus ring are in view" % at)
		await tap(KEY_DOWN)
		await process_frame
	for control: Control in options._controls.values() + options._keys.values() + [options.get_node("%Back")]:
		check(reached.has(control), "%s can be reached" % control)
	options.get_node("%Back").grab_focus()
	await tap(KEY_LEFT)
	check(root.gui_get_focus_owner() == options.get_node("%Reset"), "Reset can be reached")

	# Each kind of control, by key.
	options._controls["reduced_flash"].grab_focus()
	await tap(KEY_ENTER)
	check(settings.get_value("reduced_flash") == true, "a switch turns on")
	check(options._controls["reduced_flash"].text == "On", "and says so in words")
	options._controls["volume_music"].grab_focus()
	await tap(KEY_LEFT)
	check(is_equal_approx(settings.get_value("volume_music"), 0.65), "a slider moves by a step")
	check(options._controls["volume_music"].get_parent().get_child(-1).text == "65%", "and shows the number")
	var quality: OptionButton = options._controls["quality"]
	for way: Array in [[KEY_ESCAPE, false], [JOY_BUTTON_B, true]]:
		quality.grab_focus()
		await tap(KEY_ENTER)
		check(quality.get_popup().visible, "the choices open")
		await tap(way[0], way[1])
		check(not quality.get_popup().visible and closed[0] == 0, "%s closes only the choices" % [way])
	await tap(JOY_BUTTON_A, true)
	while quality.get_popup().get_focused_item() != 0:
		await tap(JOY_BUTTON_DPAD_UP, true)
	await tap(JOY_BUTTON_A, true)
	check(settings.get_value("quality") == "low", "quality is stored")
	settings.set_value("invert_y", true)
	check(options._controls["invert_y"].button_pressed, "a change from elsewhere shows")

	# Keys.
	for action: String in ["move_forward", "jump", "attack_light", "pause"]:
		check(options._keys.has(action), action + " can be remapped")
	check(not options._keys.has("look_up"), "a stick direction has no key row")
	var jump: Button = options._keys["jump"]
	jump.grab_focus()
	await tap(KEY_ENTER)
	check(jump.text == "Press a key", "it asks for a key")
	await tap(KEY_G)
	check(jump.text == "G" and settings.key_name("jump") == "G", "jump is on G")
	check(root.gui_get_focus_owner() == jump, "the focus stays")
	await tap(KEY_ENTER)
	await tap(KEY_ESCAPE)
	check(jump.text == "G" and closed[0] == 0, "Escape keeps the old key and the page")
	await tap(KEY_ENTER)
	await tap(JOY_BUTTON_B, true)
	check(jump.text == "G" and closed[0] == 0, "so does a pad button")
	await tap(KEY_ENTER)
	await tap(KEY_E)
	check(jump.text == "E (also Interact)", "a shared key is named: " + jump.text)
	check(options._keys["interact"].text == "E (also Jump)", "on both rows")
	# The second key of an action is shared, not the one shown first.
	settings.reset_remaps()
	settings.remap("jump", KEY_UP)
	settings.remap("guard", KEY_TAB)
	check(options._keys["move_forward"].text == "W (Up: also Jump)", "Up is named: " + options._keys["move_forward"].text)
	check(jump.text == "Up (also Move Forward)", "and on the other row: " + jump.text)
	check(options._keys["journal"].text == "J (Tab: also Guard)", "Tab is named: " + options._keys["journal"].text)
	settings.remap("sprint", KEY_W)
	check(options._keys["move_forward"].text == "W (also Sprint; Up: also Jump)", "both keys are named: " + options._keys["move_forward"].text)
	check_fits(options)
	settings.reset_remaps()
	check(options._keys["move_forward"].text == "W", "nothing is shared after a reset")
	var pause: Button = options._keys["pause"]
	pause.grab_focus()
	await tap(KEY_ENTER)
	await tap(KEY_P)
	check(pause.text == "P", "pause is on P")
	await tap(KEY_ENTER)
	await tap(KEY_ESCAPE)
	check(pause.text == "Escape" and closed[0] == 0, "pause can go back to Escape: " + pause.text)

	options.get_node("%Reset").grab_focus()
	await tap(KEY_ENTER)
	check(settings._values == defaults, "reset restores every value")
	check(settings._remaps.is_empty() and jump.text == "Space", "and every key")
	check(options._controls["reduced_flash"].text == "Off", "and shows it")

	await tap(KEY_ESCAPE)
	check(closed[0] == 1, "Escape closes")
	options.get_node("%Back").grab_focus()
	await tap(KEY_ENTER)
	check(closed[0] == 2, "Back closes")
	var after := FileAccess.get_file_as_string("user://settings.json") if FileAccess.file_exists("user://settings.json") else ""
	check(after == saved, "the player's own settings are untouched")
	finish("ui_options")
