extends SceneTree

var checks := 0
var failed := false


func _initialize() -> void:
	await process_frame
	var fades := load("res://ui/fade.gd")
	var settings := root.get_node("Settings")
	var previous: bool = settings.get_value("reduced_flash")
	settings.get("_values")["reduced_flash"] = false
	paused = true
	await fades.to_black(0.05)
	var layer: CanvasLayer = root.get_node("Fade")
	var ground: ColorRect = layer.get_child(0)
	_check(layer.visible and ground.color == Color.BLACK, "black while paused")
	_check(ground.size == root.get_visible_rect().size, "covers viewport")
	await fades.from_black(0.02)
	_check(not layer.visible and ground.color.a == 0, "hidden when transparent")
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
	settings.get("_values")["reduced_flash"] = previous
	paused = false
	if not failed:
		print("OK ui_fade ", checks)
	quit(int(failed))


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ", what)
		failed = true
