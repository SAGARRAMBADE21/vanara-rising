class_name Fade
extends CanvasLayer
## The layer lives under the viewport across scene changes. A newer fade supersedes an older one.

const UI := preload("res://ui/theme.gd")
const NUMBERS := ["One", "Two", "Three", "Four", "Five", "Six", "Seven"]

signal attached

static var _layer: Fade
var _ground := ColorRect.new()
var _card := VBoxContainer.new()
var _chapter := Label.new()
var _title := Label.new()
var _generation := 0


static func to_black(seconds: float = 0.6) -> void:
	await _begin()._fade(Color.BLACK, seconds)


static func to_white(seconds: float = 0.6) -> void:
	await _begin()._fade(Color.WHITE, seconds)


static func from_black(seconds: float = 0.6) -> void:
	await _begin()._clear(Color.BLACK, seconds)


static func from_white(seconds: float = 0.6) -> void:
	await _begin()._clear(Color.WHITE, seconds)


static func chapter_card(number: int, title: String, hold: float = 2.0, seconds: float = 0.6) -> void:
	var view := _begin()
	var generation := view._generation
	var numeral: String = NUMBERS[number - 1] if number >= 1 and number <= NUMBERS.size() else str(number)
	view._chapter.text = "Chapter " + numeral
	view._title.text = title
	await view._fade(Color.BLACK, seconds)
	if generation != view._generation:
		return
	view._card.show()
	if hold > 0:
		await view.get_tree().create_timer(hold, true, false, true).timeout
	if generation == view._generation:
		view._card.hide()
		await view._clear(Color.BLACK, seconds)


static func _begin() -> Fade:
	if not is_instance_valid(_layer):
		_layer = new()
	if not _layer.is_inside_tree():
		# The root is busy during the initial scene's _ready().
		_layer._attach.call_deferred()
	_layer._generation += 1
	_layer._card.hide()
	_layer.show()
	return _layer


func _attach() -> void:
	if not is_inside_tree():
		var tree := Engine.get_main_loop() as SceneTree
		tree.root.add_child(self)
		attached.emit()


func _init() -> void:
	_ground.color = Color(0, 0, 0, 0)


func _ready() -> void:
	name = "Fade"
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ground)
	_ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_ground.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(_card)
	_card.theme = UI.build()
	_card.add_child(_chapter)
	_chapter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chapter.add_theme_color_override("font_color", UI.BRASS)
	_card.add_child(_title)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 60)
	Settings.changed.connect(_settings_changed)


func _settings_changed(key: String) -> void:
	if key == "reduced_flash" and Settings.get_value(key):
		_ground.color = Color(Color.BLACK, _ground.color.a)


func _clear(color: Color, seconds: float) -> void:
	if _ground.color.a == 0:
		_ground.color = Color.BLACK if Settings.get_value("reduced_flash") else color
	await _fade(Color(_ground.color, 0), seconds)


func _fade(target: Color, seconds: float) -> void:
	var generation := _generation
	if not is_inside_tree():
		await attached
		if generation != _generation:
			return
	var start := _ground.color
	if start.a == 0:
		start = Color(target, 0)
	var elapsed := 0.0
	# Use real time even when paused, but never spend a whole fade on one loading frame.
	var max_step := minf(0.1, seconds * 0.5)
	var previous := Time.get_ticks_usec()
	while elapsed < seconds:
		await get_tree().process_frame
		if _generation != generation or not is_inside_tree():
			return
		var now := Time.get_ticks_usec()
		elapsed += minf((now - previous) / 1000000.0, max_step)
		previous = now
		var color := start.lerp(target, minf(elapsed / seconds, 1.0))
		_ground.color = Color(Color.BLACK, color.a) if Settings.get_value("reduced_flash") else color
	_ground.color = Color(Color.BLACK, target.a) if Settings.get_value("reduced_flash") else target
	visible = target.a > 0
