extends CanvasLayer
## What title, pause and end share: the look, and pages opened over the menu.

const MenuPad := preload("res://ui/menu_pad.gd")
const UI := preload("res://ui/theme.gd")

var page: Control


func _ready() -> void:
	MenuPad.bind()
	%Screen.theme = UI.build()
	%Ground.color = UI.GROUND
	%Name.add_theme_color_override("font_color", UI.BRASS)


## Shows the scene at `path` in place of `menu`. When it closes, the menu is back and `then` is
## called. The page is loaded only now: in Godot 4.8 load_threaded_request() on a scene whose script
## preloads another scene with a script can wait for ever.
func open_page(path: String, menu: Control, then: Callable) -> void:
	page = (load(path) as PackedScene).instantiate()
	page.connect("closed", _close_page.bind(menu, then), CONNECT_ONE_SHOT)
	menu.hide()
	menu.get_parent().add_child(page)


func _close_page(menu: Control, then: Callable) -> void:
	# It lives until the end of the frame, and must not take another press until then.
	page.process_mode = Node.PROCESS_MODE_DISABLED
	page.hide()
	page.queue_free()
	page = null
	menu.show()
	then.call()
