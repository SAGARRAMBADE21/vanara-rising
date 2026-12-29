extends SceneTree

var checks := 0
var failed := 0
var folder := DirAccess.create_temp("ui_journal")  # gone when the test ends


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


const QUESTS := """extends Node
var list: Variant = []
func chapters() -> Variant: return list
"""
const SAVE := """extends Node
class Flags:
	func contains(key: String) -> bool: return key == "a/prayed"
var flags := Flags.new()
"""


func _initialize() -> void:
	root.size = Vector2i(1920, 1080)
	await process_frame
	own_settings()

	# The real service with the game's own quests.
	root.get_node("Save").folder = folder.get_current_dir()
	var real := root.get_node("Quests")
	var journal := await show_journal("res://missing.json")
	check(texts(journal).contains("No chapter") and not journal.get_node("%Objective").visible, "nothing before the start")
	journal.free()
	check(real.jump_to("ch2_forest", "flowers"), "the service knows the outline")
	journal = await show_journal("res://missing.json")
	var now: Dictionary = real.current()
	check(journal.get_node("%Objective").text == "Objective:  " + now["text"], "the objective is the current step")
	check(journal.get_node("%EntryTitle").text == now["chapter_title"], "it opens at the current chapter")
	check(journal.get_node("%EntryText").text.count("Done:") == 2 and journal.get_node("%EntryText").text.ends_with("Now:  " + now["text"]),
			"two steps done and one current: " + journal.get_node("%EntryText").text)
	check(journal.get_node("%List").find_children("*", "Button", true, false).size() == 2, "two chapters so far")
	check_fits(journal)
	journal.free()
	check(real.restore({"version": 1, "chapter": "", "step": "", "count": 0, "opened": false, "items": {}, "finished": true}), "the end")
	journal = await show_journal("res://missing.json")
	check(journal.get_node("%List").find_children("*", "Button", true, false).size() == 7, "all seven chapters after the end")
	check(not journal.get_node("%Objective").visible and not journal.get_node("%EntryText").text.contains("Now:"), "and no objective")
	check_fits(journal)
	journal.free()

	# The real facts open the game's codex.
	var facts: RefCounted = root.get_node("Save").flags
	check(not facts.contains("ch1/prayed"), "a fresh start knows nothing")
	journal = await show_journal("res://data/codex.json")
	check(texts(journal).contains("0 of ") and not texts(journal).contains("Hanuman"), "the codex starts closed")
	journal.free()
	facts.record("ch1/prayed")
	journal = await show_journal("res://data/codex.json")
	check(texts(journal).contains("Hanuman") and not texts(journal).contains("Vikataksha"), "a recorded fact opens its entries only")
	journal.free()

	fake("Save", "extends Node")
	fake("Quests", "extends Node")
	journal = await show_journal("res://missing.json")
	check(texts(journal).contains("No chapter"), "empty services and no codex are no trouble")
	check(root.gui_get_focus_owner() == journal.get_node("%Back"), "Back has the focus")
	journal.free()

	fake("Save", SAVE)
	var quests := fake("Quests", QUESTS)
	# Answers in a shape nobody expects show nothing, and never the whole story.
	for strange: Variant in [null, 7, {}, [7, {}, {"title": "Secret"}, {"title": "Secret", "state": "odd"}]]:
		quests.list = strange
		journal = await show_journal("res://missing.json")
		check(texts(journal).contains("No chapter") and not texts(journal).contains("Secret"), "no trouble with %s" % [strange])
		journal.free()
	quests.list = [{"title": "Bare", "state": "current"}]
	journal = await show_journal("res://missing.json")
	check(journal.get_node("%EntryTitle").text == "Bare" and not journal.get_node("%Objective").visible, "a chapter without steps")
	journal.free()

	quests.list = [
		{"title": "First", "state": "done", "steps": [{"text": "Pray", "state": "done"}, {"text": "Leap", "state": "done"}]},
		{"title": "Second", "state": "current", "steps": [{"text": "Enter", "state": "done"},
			{"text": "Gather", "state": "current"}, {"text": "Secret", "state": "ahead"}]},
		{"title": "Third", "state": "ahead", "steps": [{"text": "Hidden", "state": "ahead"}]}]
	write(folder.get_current_dir().path_join("codex.json"), JSON.stringify([
		{"id": "x", "title": "The Sun", "text": "word ".repeat(80), "unlock": "a/prayed"},
		{"id": "y", "title": "Unmet", "text": "Not yet", "unlock": "c/met"},
		{"id": "z", "title": "Odd", "text": "A chapter id", "unlock": "a"},
		{"id": "n", "title": "Bare"}, {"title": "Number", "unlock": 3}, 7]))
	journal = await show_journal(folder.get_current_dir().path_join("codex.json"))
	var all := texts(journal)
	check(all.contains("First") and all.contains("Second"), "chapters so far are listed")
	check(not all.contains("Third"), "a later chapter is not given away")
	check(journal.get_node("%EntryTitle").text == "Second", "it opens at the current chapter")
	check(journal.get_node("%Objective").is_visible_in_tree() and journal.get_node("%Objective").text == "Objective:  Gather", "the objective is at the top")
	check(journal.get_node("%EntryText").text == "Done:  Enter\nNow:  Gather", "done and current steps, not the next")
	check(all.contains("The Sun") and not all.contains("Unmet") and not all.contains("Odd")
			and not all.contains("Bare") and not all.contains("Number"), "only what was found is in the codex")
	check(all.contains("1 of 6 found"), "and how much there is")
	check_fits(journal)
	await tap(JOY_BUTTON_DPAD_UP, true)
	check(journal.get_node("%EntryText").text == "Done:  Pray\nDone:  Leap", "moving up shows the first chapter")
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	check(journal.get_node("%EntryTitle").text == "The Sun", "moving down reaches the codex")
	check_fits(journal)
	await tap(KEY_DOWN)
	check(root.gui_get_focus_owner() == journal.get_node("%Back"), "and then Back")
	var closed := [0]
	journal.closed.connect(func() -> void: closed[0] += 1)
	await tap(KEY_ENTER)
	await tap(KEY_ESCAPE)
	check(closed[0] == 2, "Back and Escape close")
	var focus := root.gui_get_focus_owner()
	await tap(KEY_TAB)
	await tap(KEY_J)
	await tap(JOY_BUTTON_BACK, true)
	check(closed[0] == 5, "so do Tab, J and the pad's button")
	var held := InputEventKey.new()
	held.physical_keycode = KEY_TAB
	held.keycode = KEY_TAB
	held.pressed = true
	held.echo = true
	Input.parse_input_event(held)
	Input.flush_buffered_events()
	check(closed[0] == 5 and root.gui_get_focus_owner() == focus, "a held Tab neither closes nor moves the focus")
	journal.free()

	# A long list scrolls with the focus, ring included.
	var many: Array = []
	for i in 30:
		many.append({"id": str(i), "title": "Entry %d" % i, "text": "Text", "unlock": "a/prayed"})
	write(folder.get_current_dir().path_join("codex.json"), JSON.stringify(many))
	journal = await show_journal(folder.get_current_dir().path_join("codex.json"))
	for code: int in [KEY_DOWN, KEY_UP]:
		for i in 28:
			await tap(code)
			var at := root.gui_get_focus_owner()
			check(journal.get_node("%Scroll").get_global_rect().encloses(at.get_global_rect().grow(3.0)), at.text + " is in view")
	journal.free()

	write(folder.get_current_dir().path_join("codex.json"), "[{ broken")
	journal = await show_journal(folder.get_current_dir().path_join("codex.json"))
	check(texts(journal).contains("Nothing is written"), "a broken codex is no trouble")
	journal.free()

	# The game's own codex, once everything is found.
	fake("Save", SAVE.replace('key == "a/prayed"', "true"))
	journal = await show_journal("res://data/codex.json")
	var list := journal.get_node("%List")
	check(list.find_children("*", "Button", true, false).size() > 20, "the game's codex is listed")
	for button: Button in list.find_children("*", "Button", true, false):
		button.grab_focus()
		await process_frame
		check(not journal.get_node("%EntryText").text.is_empty(), button.text + " has its text")
		check_fits(journal)
	finish("ui_journal")


func show_journal(codex: String) -> Control:
	var journal: Control = load("res://ui/journal.tscn").instantiate()
	journal.codex_path = codex
	root.add_child(journal)
	await process_frame
	await process_frame
	return journal


func texts(journal: Control) -> String:
	var all := ""
	for node: Node in journal.get_node("%List").get_children():
		all += node.text + "\n"
	return all


func write(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
