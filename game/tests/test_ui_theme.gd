extends SceneTree

var checks := 0
var failed := false


func _initialize() -> void:
	await process_frame
	var ui := load("res://ui/theme.gd")
	var menu := VBoxContainer.new()
	menu.theme = ui.build()
	root.add_child(menu)
	var label := Label.new()
	menu.add_child(label)
	_check(label.get_theme_color("font_color") == Color("#f3e6cf"), "parchment")
	_check(label.get_theme_font_size("font_size") >= 24, "readable type")
	var panel: StyleBoxFlat = menu.get_theme_stylebox("panel", "PanelContainer")
	_check(panel.bg_color.a < 1 and panel.bg_color.get_luminance() < 0.1, "dark ground")
	_check(panel.border_color == Color("#d9a441"), "brass")
	var defaults := ThemeDB.get_default_theme()
	for control: Control in [Button.new(), OptionButton.new(), CheckButton.new()]:
		menu.add_child(control)
		var focus: StyleBoxFlat = control.get_theme_stylebox("focus")
		_check(defaults.has_stylebox("focus", control.get_class()) and not focus.draw_center
				and focus.border_width_left >= 3, control.get_class())
	for slider: Slider in [HSlider.new(), VSlider.new()]:
		menu.add_child(slider)
		slider.grab_focus()
		var type := slider.get_class()
		var icon := slider.get_theme_icon("grabber_highlight")
		_check(slider.has_focus() and defaults.has_icon("grabber_highlight", type)
				and icon.get_width() > slider.get_theme_icon("grabber").get_width(), type + " thumb")
		_check(defaults.has_stylebox("grabber_area_highlight", type)
				and slider.get_theme_stylebox("grabber_area_highlight") !=
				slider.get_theme_stylebox("grabber_area"), type + " track")
	var pressed: StyleBoxFlat = menu.get_theme_stylebox("pressed", "Button")
	_check(pressed.border_color == Color("#e8842c"), "saffron")
	menu.free()
	if not failed:
		print("OK ui_theme ", checks)
	quit(int(failed))


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ", what)
		failed = true
