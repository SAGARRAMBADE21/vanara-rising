extends CanvasLayer

const UI := preload("res://ui/theme.gd")
const LETTERS_PER_SECOND := 36.0

@onready var dialogue := get_node_or_null("/root/Dialogue")
@onready var line: Label = %Text
var letters := 0.0


func _ready() -> void:
	$Bottom.theme = UI.build()
	var bar := UI.panel(Color("#100b09f7"))
	bar.set_corner_radius_all(0)
	bar.set_border_width_all(0)
	bar.border_width_top = 2
	$Bottom.add_theme_stylebox_override("panel", bar)
	%Speaker.add_theme_color_override("font_color", UI.BRASS)
	%Hint.add_theme_color_override("font_color", UI.MUTED)
	if dialogue and dialogue.has_signal("line_shown"):
		dialogue.connect("line_shown", _show_line)
	if dialogue and dialogue.has_signal("closed"):
		dialogue.connect("closed", _close)
	Settings.changed.connect(_settings_changed)
	_close(&"")


func _show_line(speaker: StringName, text: String, _mood: StringName) -> void:
	%Speaker.text = String(speaker).capitalize()
	line.text = text
	letters = 0
	line.visible_characters = 0
	show()
	set_process_input(true)
	if text.is_empty() or Settings.get_value("reduced_motion"):
		_reveal()
	else:
		set_process(true)
		_hint()


func _process(delta: float) -> void:
	letters += delta * LETTERS_PER_SECOND
	line.visible_characters = int(letters)
	if line.visible_characters >= line.get_total_character_count():
		_reveal()


func _settings_changed(key: String) -> void:
	if visible and key == "input":
		_hint()
	if visible and key == "reduced_motion" and Settings.get_value(key):
		_reveal()


func _hint() -> void:
	var action := "Reveal" if is_processing() else "Continue"
	%Hint.text = "%s    [ %s ]" % [action, Settings.key_name("interact")]


func _reveal() -> void:
	set_process(false)
	line.visible_characters = -1
	_hint()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") or event.is_action_pressed("jump") \
			or event.is_action_pressed("attack_light"):
		get_viewport().set_input_as_handled()
		if is_processing():
			_reveal()
		elif dialogue.has_method("advance"):
			dialogue.call("advance")


func _close(_id: StringName) -> void:
	hide()
	set_process(false)
	set_process_input(false)
