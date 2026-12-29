extends "res://ui/menu_screen.gd"
## The closing card, and the credits copied from docs/credits.md.

signal finished

const PIXELS_PER_SECOND := 45.0

var credits_path := "res://ui/credits.txt"
var _rolling := true
var _at := 0.0

@onready var _scroll: ScrollContainer = %Scroll


func _ready() -> void:
	super()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rolling = not Settings.get_value("reduced_motion")
	if FileAccess.file_exists(credits_path):
		for line in FileAccess.get_file_as_string(credits_path).split("\n"):
			_add_line(line.strip_edges())
	%Done.pressed.connect(finished.emit)
	%Done.grab_focus()


func _process(delta: float) -> void:
	var room := _scroll.get_v_scroll_bar().max_value - _scroll.get_v_scroll_bar().page
	var push := Input.get_axis("ui_up", "ui_down")
	if push or int(_at) != _scroll.scroll_vertical:  # by hand, or with the wheel
		_rolling = false
		_at = _scroll.scroll_vertical + push * 600.0 * delta
	elif _rolling:
		_at += PIXELS_PER_SECOND * delta
	_at = clampf(_at, 0.0, room)
	_scroll.scroll_vertical = int(_at)


## Reads the little Markdown a credits page needs: headings, lists, bold and links.
func _add_line(line: String) -> void:
	var label := Label.new()
	if line.begins_with("#"):
		line = line.lstrip("# ")
		label.add_theme_color_override("font_color", UI.BRASS)
		label.add_theme_font_size_override("font_size", 34)
	elif line.begins_with("- ") or line.begins_with("* "):
		line = line.substr(2)
	var link := RegEx.create_from_string("\\[([^\\]]*)\\]\\([^)]*\\)")
	label.text = link.sub(line, "$1", true).replace("**", "")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Credits.add_child(label)
