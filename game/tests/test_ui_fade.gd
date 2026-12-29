extends SceneTree

var checks := 0
var failed := false


class Level extends Node:
	var done := false
	var loaded := false

	func _ready() -> void:
		_start_fade()
		if not get_tree().root.is_node_ready():
			# Waiting for a threaded load flushes deferred calls before the root is unlocked.
			var path := "res://ui/dialogue_view.tscn"
			if ResourceLoader.load_threaded_request(path) == OK:
				loaded = ResourceLoader.load_threaded_get(path) is PackedScene

	func _start_fade() -> void:
		await load("res://ui/fade.gd").from_black(0.05)
		done = true


func _initialize() -> void:
	# Install the level before Godot readies the root, just like a startup scene.
	var startup := Level.new()
	root.add_child(startup)
	await startup.ready
	_check(startup.loaded and not startup.done, "threaded load cannot finish a startup fade")
	await process_frame
	var fades := load("res://ui/fade.gd")
	var settings := root.get_node("Settings")
	var previous: bool = settings.get_value("reduced_flash")
	settings.get("_values")["reduced_flash"] = false
	var first := root.get_node_or_null("Fade")
	_check(first != null and first.get_child(0).color == Color.BLACK, "startup frame covered")
	await _check_eventually(func() -> bool: return startup.done, "startup fade returns")
	startup.free()
	# Simulate a run with no existing fade layer when a level enters during play.
	if first != null:
		first.free()
	var later := Level.new()
	root.add_child(later)
	first = root.get_node_or_null("Fade")
	_check(first != null and first.visible and first.get_child(0).color == Color.BLACK,
			"first use during play covers the scene immediately")
	await _check_eventually(func() -> bool: return later.done, "mid-game fade returns")
	later.free()
	if first == null:
		quit(1)
		return
	paused = true
	Engine.time_scale = 0
	fades.to_black(0.02)
	await _check_eventually(func() -> bool: return first.get_child(0).color == Color.BLACK,
			"unscaled fade")
	Engine.time_scale = 1
	root.remove_child(first)
	await fades.to_black(0.05)
	var layer: CanvasLayer = root.get_node("Fade")
	_check(layer == first and layer.layer > 10, "reattached above menus")
	var ground: ColorRect = layer.get_child(0)
	_check(layer.visible and ground.color == Color.BLACK, "black while paused")
	_check(ground.size == root.get_visible_rect().size, "covers viewport")
	fades.from_black(0.2)
	OS.delay_msec(250)  # The new scene keeps building after starting its fade.
	await process_frame
	_check(ground.color.a > 0 and ground.color.a < 1, "long first frame preserves fade")
	await _check_eventually(func() -> bool: return not layer.visible and ground.color.a == 0,
			"hidden when transparent")
	await fades.to_white(0.02)
	_check(layer.visible and ground.color == Color.WHITE, "white")
	settings.get("_values")["reduced_flash"] = true
	settings.changed.emit("reduced_flash")
	_check(ground.color == Color.BLACK, "white removed when setting changes")
	await fades.from_white(0)
	await fades.to_white(0.02)
	_check(ground.color == Color.BLACK, "no white with reduced flash")
	await fades.from_white(0.02)
	_check(not layer.visible, "safe return")
	fades.chapter_card(1, "The River at Dawn", 0.15, 0)
	var card: VBoxContainer = ground.get_child(0).get_child(0)
	_check(card.is_visible_in_tree() and card.get_child(0).text == "Chapter One", "chapter")
	_check(card.get_child(1).text == "The River at Dawn", "chapter title")
	await fades.to_black(0)
	await create_timer(0.2).timeout
	_check(layer.visible and not card.visible, "interrupted card cannot clear new fade")
	await fades.chapter_card(7, "The Leap", 0.01, 0.02)
	_check(not layer.visible and card.get_child(0).text == "Chapter Seven", "chapter completes")
	await _check_duration(fades, ground)
	settings.get("_values")["reduced_flash"] = previous
	paused = false
	if not failed:
		print("OK ui_fade ", checks)
	quit(int(failed))


func _check_duration(fades: Script, ground: ColorRect) -> void:
	# Exclude stalls beyond the 100 ms frame cap and allow one frame of rounding.
	var elapsed := 0
	var previous := Time.get_ticks_usec()
	fades.to_black(0.2)
	while ground.color.a < 1 and elapsed <= 300000:
		await process_frame
		var now := Time.get_ticks_usec()
		elapsed += mini(now - previous, 100000)
		previous = now
	_check(ground.color.a == 1 and elapsed >= 190000 and elapsed <= 300000,
			"0.2 s fade duration excluding stalls, measured %d us" % elapsed)


# A SceneTreeTimer counts the frame that created it. Fades cap each frame's progress.
func _check_eventually(condition: Callable, what: String) -> void:
	var deadline := Time.get_ticks_msec() + 2000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(condition.call(), what)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ", what)
		failed = true
