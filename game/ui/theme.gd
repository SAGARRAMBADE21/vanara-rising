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
	for type: String in ["Label", "Button", "CheckBox", "CheckButton", "OptionButton",
			"PopupMenu", "LineEdit", "ItemList"]:
		theme.set_color("font_color", type, PARCHMENT)
	for type: String in ["Button", "CheckBox", "CheckButton", "OptionButton", "PopupMenu",
			"ItemList", "TabBar"]:
		theme.set_color("font_disabled_color", type, MUTED)
	for type: String in ["Button", "CheckBox", "CheckButton", "OptionButton"]:
		theme.set_color("font_focus_color", type, PARCHMENT)
		theme.set_color("font_hover_color", type, PARCHMENT)
		theme.set_color("font_pressed_color", type, BRASS)
	theme.set_color("font_hover_color", "PopupMenu", PARCHMENT)
	theme.set_color("font_selected_color", "TabBar", BRASS)
	theme.set_color("font_hovered_color", "TabBar", PARCHMENT)
	theme.set_color("font_unselected_color", "TabBar", PARCHMENT)
	theme.set_color("default_color", "RichTextLabel", PARCHMENT)
	theme.set_color("font_outline_color", "Label", Color("#100b08ca"))
	theme.set_constant("outline_size", "Label", 4)
	for type: String in ["Panel", "PanelContainer", "PopupMenu", "ItemList", "LineEdit"]:
		theme.set_stylebox("panel" if type != "LineEdit" else "normal", type, panel())

	var focus := panel(Color.TRANSPARENT)
	focus.draw_center = false
	focus.set_border_width_all(3)
	focus.set_expand_margin_all(3)
	for type: String in ["Button", "CheckBox", "CheckButton", "OptionButton",
			"LineEdit", "ItemList", "ScrollContainer", "RichTextLabel"]:
		theme.set_stylebox("focus", type, focus)
	theme.set_stylebox("tab_focus", "TabBar", focus)
	# Sliders use the highlighted thumb on keyboard focus, even at minimum value.
	var thumb := GradientTexture2D.new()
	thumb.width = 30
	thumb.height = 30
	thumb.fill = GradientTexture2D.FILL_RADIAL
	thumb.fill_from = Vector2(0.5, 0.5)
	thumb.fill_to = Vector2(1, 0.5)
	thumb.gradient = Gradient.new()
	thumb.gradient.offsets = PackedFloat32Array([0, 0.48, 0.54, 0.68, 0.74, 0.91, 1])
	thumb.gradient.colors = PackedColorArray([SAFFRON, SAFFRON, GROUND, GROUND,
			PARCHMENT, PARCHMENT, Color(PARCHMENT, 0)])
	var track := StyleBoxFlat.new()
	track.bg_color = BRASS
	track.set_expand_margin_all(2)
	track.set_corner_radius_all(3)
	for type: String in ["HSlider", "VSlider"]:
		theme.set_icon("grabber_highlight", type, thumb)
		theme.set_stylebox("grabber_area_highlight", type, track)
	var hover := panel(Color("#50311e"), BRASS)
	for type: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, panel(Color("#302119f0"), Color("#926d38")))
		theme.set_stylebox("hover", type, hover)
		theme.set_stylebox("pressed", type, panel(Color("#3e2216"), SAFFRON))
		theme.set_stylebox("disabled", type, panel(GROUND, Color("#614d3f")))
	theme.set_stylebox("hover", "PopupMenu", hover)
	theme.set_constant("v_separation", "PopupMenu", 18)
	theme.set_constant("separation", "VBoxContainer", 14)
	theme.set_constant("separation", "HBoxContainer", 18)
	return theme
