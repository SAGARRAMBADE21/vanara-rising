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


class Player extends Node:
	var presses := 0
	var releases := 0
	var ticks := 0

	func _physics_process(_delta: float) -> void:
		ticks += 1
		for action: String in ["jump", "dodge", "pause", "journal"]:
			presses += int(Input.is_action_just_pressed(action))
			releases += int(Input.is_action_just_released(action))


class Holder extends Node:
	var journals := 0

	func _unhandled_input(event: InputEvent) -> void:
		journals += int(event.is_action_pressed("journal"))
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			get_tree().paused = false


func _initialize() -> void:
	root.size = Vector2i(1920, 1080)
	await process_frame
	own_settings()
	var player := Player.new()
	root.add_child(player)
	var pause: Node = load("res://ui/pause.tscn").instantiate()
	var seen: Array = []
	# Both ways out must find the game running again.
	pause.back_to_checkpoint.connect(func() -> void: seen.append(["checkpoint", paused]))
	pause.back_to_title.connect(func() -> void: seen.append(["title", paused]))
	root.add_child(pause)
	var screen: Control = pause.get_node("%Screen")
	await process_frame
	check(not screen.visible and not paused, "starts closed")

	await tap(KEY_ESCAPE)
	await process_frame
	check(screen.visible and paused, "Escape opens it and stops the game")
	check(root.gui_get_focus_owner() == pause.get_node("%Continue"), "Continue has the focus")
	check_fits(pause)

	# Every way of closing: key, pad, and whether it closes on letting go. What closed it must not
	# reach the player. Letting go of Escape, Start or B comes later, whenever the finger lifts.
	for way: Array in [[KEY_ESCAPE, false, false], [KEY_SPACE, false, true], [KEY_ENTER, false, true],
			[JOY_BUTTON_START, true, false], [JOY_BUTTON_B, true, false], [JOY_BUTTON_A, true, true]]:
		if not screen.visible:
			pause.open()
			await process_frame
		player.presses = 0
		player.releases = 0
		await tap(way[0], way[1])
		check(not screen.visible, "%s closes it" % [way])
		await settle()
		check(not paused, "%s lets the game run" % [way])
		check(player.presses == 0, "%s does not reach the player" % [way])
		check(not way[2] or player.releases == 0, "nor does letting go of %s" % [way])
	check(player.ticks > 0, "the player ran")

	for name: String in ["Options", "Journal"]:
		pause.open()
		var button: Button = pause.get_node("%" + name)
		button.grab_focus()
		await tap(KEY_ENTER)
		check(pause.page != null and pause.page.name == name, name + " opens")
		await tap(JOY_BUTTON_START, true)
		check(pause.page != null and paused, "Start does nothing under " + name)
		await tap(KEY_ESCAPE)
		check(pause.page == null and screen.visible and paused, "Escape closes only " + name)
		check(root.gui_get_focus_owner() == button, "the focus is back on " + name)
		pause.close()
		await settle()

	# The journal straight from the game: one press opens it, one press goes back to the game.
	for way: Array in [[KEY_J, KEY_J, false], [KEY_TAB, KEY_TAB, false], [KEY_J, KEY_ESCAPE, false],
			[JOY_BUTTON_BACK, JOY_BUTTON_BACK, true], [JOY_BUTTON_BACK, JOY_BUTTON_B, true]]:
		await tap(way[0], way[2])
		check(paused and pause.page != null and pause.page.name == "Journal", "%s opens the journal" % [way])
		check(not pause.get_node("%Menu").visible, "without the menu")
		check_fits(pause)
		player.presses = 0
		await tap(way[1], way[2])
		check(pause.page == null and not screen.visible, "%s closes it, and pause stays shut" % [way])
		await settle()
		check(not paused and not screen.visible, "the game runs after %s" % [way])
		check(player.presses == 0, "%s does not reach the player" % [way])
	await tap(KEY_ESCAPE)
	check(screen.visible and pause.get_node("%Menu").visible and pause.page == null, "then Escape opens the pause menu as before")
	pause.get_node("%Journal").grab_focus()
	await tap(KEY_ENTER)
	await tap(KEY_TAB)
	check(pause.page == null and paused and root.gui_get_focus_owner() == pause.get_node("%Journal"),
			"from the menu, Tab goes back to the menu and leaves the focus on Journal")
	pause.close()
	await settle()

	# Two presses before the next frame are two presses, and a page closes once.
	pause.open_journal()
	send(KEY_J)
	send(KEY_ESCAPE)
	check(pause.page == null and not screen.visible, "J and Escape in one frame close the journal")
	await settle()
	check(not paused and not screen.visible, "and the game runs, with pause shut")
	for name: String in ["Journal", "Options"]:
		pause.open()
		pause.get_node("%" + name).pressed.emit()
		send(KEY_ESCAPE)
		check(pause.page == null and screen.visible, "the first Escape closes " + name)
		send(KEY_ESCAPE)
		check(not screen.visible, "the second closes the menu")
		await settle()
		check(not paused, "and the game runs")

	# When something else holds the pause it gets the presses, wherever it stands in the tree.
	for before: bool in [true, false]:
		var holder := Holder.new()
		holder.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		root.add_child(holder)
		root.move_child(holder, pause.get_index() if before else -1)
		paused = true
		send(KEY_J)
		check(holder.journals == 1 and paused and not screen.visible, "it sees J")
		send(KEY_ESCAPE)
		check(not paused and not screen.visible, "and Escape, and lets the game run")
		holder.free()

	# With other keys.
	var settings := root.get_node("Settings")
	settings.remap("journal", KEY_K)
	await tap(KEY_J)
	check(pause.page == null and not paused, "J does nothing once the journal is on K")
	await tap(KEY_K)
	check(pause.page != null and paused, "K opens it")
	await tap(KEY_K)
	await settle()
	check(pause.page == null and not paused, "and closes it")
	settings.reset_remaps()

	for name: String in ["Checkpoint", "Title"]:
		pause.open()
		pause.get_node("%" + name).grab_focus()
		await tap(KEY_ENTER)
		await settle()
	check(seen == [["checkpoint", false], ["title", false]], "both ways out: %s" % [seen])

	paused = true
	pause.open()
	check(not screen.visible, "stays closed when something else holds the pause")
	paused = false
	finish("ui_pause")


## Presses and lets go within the frame.
func send(code: int) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func settle() -> void:
	for i in 4:
		await physics_frame
		await process_frame
