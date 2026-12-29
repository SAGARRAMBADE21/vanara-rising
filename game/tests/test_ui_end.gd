extends SceneTree

var checks := 0
var failed := 0
var folder := DirAccess.create_temp("ui_end")  # gone when the test ends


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
	settings.set_value("reduced_motion", false)
	var end: Node = await show_end("res://missing.txt")
	check(end.get_node("%Credits").get_child_count() == 0, "no credits file is no trouble")
	check(root.gui_get_focus_owner() == end.get_node("%Done"), "the button has the focus")
	check_fits(end)
	var done := [0]
	end.finished.connect(func() -> void: done[0] += 1)
	await tap(KEY_ENTER)
	check(done[0] == 1, "Enter finishes")
	end.free()

	var text := "# Credits\n\n- Made with **Godot** and [Blender](https://example.org)\n" + "A line\n".repeat(80)
	FileAccess.open(folder.get_current_dir().path_join("credits.txt"), FileAccess.WRITE).store_string(text)
	end = await show_end(folder.get_current_dir().path_join("credits.txt"))
	var lines := end.get_node("%Credits").get_children()
	check(lines[0].text == "Credits", "a heading loses its marks")
	check(lines[2].text == "Made with Godot and Blender", "so do lists, bold and links: " + lines[2].text)
	check_fits(end)
	var scroll: ScrollContainer = end.get_node("%Scroll")
	await create_timer(1.0).timeout
	check(scroll.scroll_vertical > 10, "the credits roll: %d" % scroll.scroll_vertical)
	end.free()

	settings.set_value("reduced_motion", true)
	end = await show_end(folder.get_current_dir().path_join("credits.txt"))
	scroll = end.get_node("%Scroll")
	await create_timer(0.5).timeout
	check(scroll.scroll_vertical == 0, "with less motion they stand still")
	var press := InputEventAction.new()
	press.action = "ui_down"
	press.pressed = true
	Input.parse_input_event(press)
	await create_timer(0.5).timeout
	check(scroll.scroll_vertical > 50, "and move by hand: %d" % scroll.scroll_vertical)
	settings.set_value("reduced_motion", false)
	end.free()

	end = await show_end("res://ui/credits.txt")
	check(end.get_node("%Credits").get_child_count() > 10, "the game's credits are shown")
	check_fits(end)
	var after := FileAccess.get_file_as_string("user://settings.json") if FileAccess.file_exists("user://settings.json") else ""
	check(after == saved, "the player's own settings are untouched")
	finish("ui_end")


func show_end(credits: String) -> Node:
	var end: Node = load("res://ui/end.tscn").instantiate()
	end.credits_path = credits
	root.add_child(end)
	await process_frame
	await process_frame
	return end
