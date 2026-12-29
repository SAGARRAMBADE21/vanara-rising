extends CanvasLayer
## The bars of a wide picture, the fade over it and the hint for skipping. Under the interface, so that dialogue stays readable.

const RATIO := 2.39
const SLIDE_SECONDS := 0.5
const HINT_SECONDS := 4.0

var _cover := ColorRect.new()
var _top := ColorRect.new()
var _bottom := ColorRect.new()
var _hint := Label.new()
var _line := ColorRect.new()
var _open := false
var _amount := 0.0
var _held := 0.0
var _hint_left := 0.0


func _ready() -> void:
	layer = 0
	_top.color = Color.BLACK
	_bottom.color = Color.BLACK
	_line.color = Color("#d9a441")
	_hint.theme = load("res://ui/theme.gd").build()
	_hint.add_theme_font_size_override("font_size", 22)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for node: Control in [_cover, _top, _bottom, _hint, _line]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(node)
	_cover.color = Color.TRANSPARENT
	hide()


func open() -> void:
	_open = true
	_held = 0.0
	_hint_left = HINT_SECONDS
	_hint.text = "Hold %s to skip" % Settings.key_name("interact")
	_cover.color = Color.TRANSPARENT
	_layout()
	show()


## The picture comes back gently, also after a fade to black.
func close() -> void:
	_open = false
	_held = 0.0
	_hint_left = 0.0


func cover(color: Color, opacity: float) -> void:
	_cover.color = Color(color, opacity)


func hint(held: float) -> void:
	_held = clampf(held, 0.0, 1.0)


func _process(delta: float) -> void:
	if not visible:
		return
	var by := 1.0 if Settings.get_value("reduced_motion") else delta / SLIDE_SECONDS
	_amount = move_toward(_amount, 1.0 if _open else 0.0, by)
	_hint_left -= delta
	if not _open:
		_cover.color.a = move_toward(_cover.color.a, 0.0, delta / SLIDE_SECONDS)
		if _amount == 0.0 and _cover.color.a == 0.0:
			hide()
	_layout()


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var bar := maxf((view.y - view.x / RATIO) * 0.5, view.y * 0.06) * smoothstep(0.0, 1.0, _amount)
	_cover.size = view
	_top.size = Vector2(view.x, bar)
	_bottom.size = Vector2(view.x, bar)
	_bottom.position.y = view.y - bar
	_hint.visible = _open and (_held > 0.0 or _hint_left > 0.0)
	_hint.modulate.a = 1.0 if _held > 0.0 else clampf(_hint_left, 0.0, 0.7)
	_hint.size = _hint.get_combined_minimum_size()
	_hint.position = Vector2(view.x - _hint.size.x - 48.0, view.y - bar * 0.5 - _hint.size.y * 0.5)
	_line.visible = _open and _held > 0.0
	_line.size = Vector2(_hint.size.x * _held, 2.0)
	_line.position = _hint.position + Vector2(0.0, _hint.size.y + 2.0)
