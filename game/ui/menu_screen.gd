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


## Shows `scene` in place of `menu`, and returns to `opener` when it closes.
func open_page(scene: PackedScene, menu: Control, opener: Control) -> void:
	page = scene.instantiate()
	page.connect("closed", _close_page.bind(menu, opener))
	menu.hide()
	menu.get_parent().add_child(page)


func _close_page(menu: Control, opener: Control) -> void:
	page.queue_free()
	page = null
	menu.show()
	opener.grab_focus()
