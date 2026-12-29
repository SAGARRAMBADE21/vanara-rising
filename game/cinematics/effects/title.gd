extends "res://cinematics/effects/effect.gd"
## The name of the game over the picture. It lies under the fade, so a fade to black takes it along.

const Look := preload("res://ui/theme.gd")
const NAME := "Vanara Rising"

var _all: Control
var _line: ColorRect


func _begin() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	_all = Control.new()
	_all.set_anchors_preset(Control.PRESET_FULL_RECT)
	_all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_all)
	var letters := FontVariation.new()
	letters.base_font = ThemeDB.fallback_font
	letters.spacing_glyph = 14
	letters.spacing_space = 18
	var label := Label.new()
	label.text = NAME.to_upper()
	label.add_theme_font_override("font", letters)
	label.add_theme_font_size_override("font_size", 86)
	label.add_theme_color_override("font_color", Look.PARCHMENT)
	label.add_theme_color_override("font_shadow_color", Color(0.06, 0.04, 0.03, 0.55))
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.add_theme_constant_override("shadow_outline_size", 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_all.add_child(label)
	_line = ColorRect.new()
	_line.color = Look.BRASS
	_line.anchor_left = 0.5
	_line.anchor_right = 0.5
	_line.anchor_top = 0.5
	_line.anchor_bottom = 0.5
	_line.offset_top = 66.0
	_line.offset_bottom = 68.0
	_all.add_child(_line)


func _show(part: float) -> void:
	_all.modulate.a = _swell(part, 0.25, 0.85)
	var half := 210.0 * smoothstep(0.05, 0.5, part)
	_line.offset_left = -half
	_line.offset_right = half
