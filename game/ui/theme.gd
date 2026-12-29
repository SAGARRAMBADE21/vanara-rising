extends RefCounted
## Apply build() to a root Control so its children share the same theme.

const BRASS := Color("#d9a441")
const SAFFRON := Color("#e8842c")
const PARCHMENT := Color("#f3e6cf")
const GROUND := Color("#1b1411eb")
const MUTED := Color("#baa994")


static func panel(fill: Color = GROUND, edge: Color = BRASS) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_border_width_all(1)
	box.border_color = edge
	box.set_corner_radius_all(4)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 28
	for type: String in ["Label", "RichTextLabel", "Button", "CheckBox", "CheckButton",
			"OptionButton", "PopupMenu", "LineEdit", "ItemList", "TabBar"]:
		theme.set_color("font_color", type, PARCHMENT)
		theme.set_color("font_disabled_color", type, MUTED)
		theme.set_color("font_focus_color", type, PARCHMENT)
		theme.set_color("font_hover_color", type, PARCHMENT)
		theme.set_color("font_pressed_color", type, BRASS)
	theme.set_color("default_color", "RichTextLabel", PARCHMENT)
	theme.set_color("font_outline_color", "Label", Color("#100b08ca"))
	theme.set_constant("outline_size", "Label", 4)
	for type: String in ["Panel", "PanelContainer", "PopupMenu", "ItemList", "LineEdit"]:
		theme.set_stylebox("panel" if type != "LineEdit" else "normal", type, panel())

	var focus := panel(Color.TRANSPARENT)
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.set_expand_margin_all(3)
	for type: String in ["Button", "CheckBox", "CheckButton", "OptionButton", "HSlider",
			"VSlider", "LineEdit", "ItemList", "TabBar", "ScrollContainer", "RichTextLabel"]:
		theme.set_stylebox("focus", type, focus)
	var hover := panel(Color("#50311e"), BRASS)
	for type: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, panel(Color("#302119f0"), Color("#926d38")))
		theme.set_stylebox("hover", type, hover)
		theme.set_stylebox("pressed", type, panel(Color("#3e2216"), SAFFRON))
		theme.set_stylebox("hover_pressed", type, hover)
		theme.set_stylebox("disabled", type, panel(GROUND, Color("#614d3f")))
	theme.set_stylebox("hover", "PopupMenu", hover)
	theme.set_constant("v_separation", "PopupMenu", 18)
	theme.set_constant("separation", "VBoxContainer", 14)
	theme.set_constant("separation", "HBoxContainer", 18)
	return theme
