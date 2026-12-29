extends Control
## Every option in Settings, the keys, and a way back to the defaults.

signal closed

const MenuPad := preload("res://ui/menu_pad.gd")
const UI := preload("res://ui/theme.gd")

## A heading stands before the setting named here, in the order of Settings.DEFAULTS.
const HEADINGS := {
	"reduced_flash": "Comfort", "mouse_sensitivity": "Camera",
	"volume_master": "Volume", "quality": "Picture",
}
const LABELS := {
	"reduced_flash": "Reduced flash", "reduced_motion": "Reduced motion", "reduced_detail": "Reduced detail",
	"camera_shake": "Camera shake",
	"mouse_sensitivity": "Mouse sensitivity", "pad_sensitivity": "Pad sensitivity", "invert_y": "Invert up and down",
	"volume_master": "Everything", "volume_music": "Music", "volume_effects": "Effects",
	"volume_ambience": "Surroundings", "volume_voice": "Voices",
}
const CHOICES := {"quality": ["low", "medium", "high"]}

var _controls: Dictionary[String, Control] = {}
var _keys: Dictionary[String, Button] = {}
var _waiting := ""  # the action that waits for its new key

@onready var _rows: VBoxContainer = %Rows


func _ready() -> void:
	MenuPad.bind()
	theme = UI.build()
	%Ground.color = UI.GROUND
	%Heading.add_theme_color_override("font_color", UI.BRASS)
	for key: String in Settings.DEFAULTS:
		if HEADINGS.has(key):
			_add_heading(HEADINGS[key])
		_add_setting(key)
	_add_heading("Keys")
	for action: String in Settings.ACTIONS:
		if Settings.ACTIONS[action].has("keys") or Settings.ACTIONS[action].has("mouse"):
			_add_key(action)
	_on_changed("input")
	Settings.changed.connect(_on_changed)
	%Reset.pressed.connect(_reset)
	%Back.pressed.connect(closed.emit)
	_controls[Settings.DEFAULTS.keys()[0]].grab_focus()


func _input(event: InputEvent) -> void:
	if _waiting.is_empty():
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if not event.pressed or event.echo:
			return
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		var action := _waiting
		_stop_waiting()
		# Escape cancels, except for the action that has it by default.
		if code and (code != KEY_ESCAPE or KEY_ESCAPE in Settings.ACTIONS[action].get("keys", [])):
			Settings.remap(action, code)
	elif (event is InputEventMouseButton or event is InputEventJoypadButton) and event.pressed:
		get_viewport().set_input_as_handled()
		_stop_waiting()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _reset() -> void:
	for key: String in Settings.DEFAULTS:
		Settings.set_value(key, Settings.DEFAULTS[key])
	Settings.reset_remaps()


func _on_changed(key: String) -> void:
	if key == "input":
		for action in _keys:
			_keys[action].text = _key_text(action)
	elif _controls.has(key):
		_show_value(key)


func _add_heading(text: String) -> void:
	var heading := Label.new()
	heading.text = text
	heading.add_theme_color_override("font_color", UI.BRASS)
	heading.add_theme_font_size_override("font_size", 34)
	_rows.add_child(heading)


func _add_row(text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	control.custom_minimum_size.x = 420
	row.add_child(label)
	row.add_child(control)
	_rows.add_child(row)


func _add_setting(key: String) -> void:
	var control: Control
	match typeof(Settings.DEFAULTS[key]):
		TYPE_BOOL:
			var switch := CheckButton.new()
			switch.toggled.connect(func(on: bool) -> void: Settings.set_value(key, on))
			control = switch
		TYPE_FLOAT:
			var slider := HSlider.new()
			var volume := key.begins_with("volume")
			slider.min_value = 0.0 if volume else 0.1
			slider.max_value = 1.0 if volume else 3.0
			slider.step = 0.05 if volume else 0.1
			slider.scrollable = false  # the wheel scrolls the page
			slider.size_flags_vertical = SIZE_SHRINK_CENTER
			slider.value_changed.connect(func(value: float) -> void: Settings.set_value(key, value))
			control = slider
		_:
			var choice := OptionButton.new()
			for option: String in CHOICES[key]:
				choice.add_item(option.capitalize())
			choice.item_selected.connect(func(at: int) -> void: Settings.set_value(key, CHOICES[key][at]))
			control = choice
	_controls[key] = control
	_add_row(LABELS.get(key, key.capitalize()), control)
	if control is HSlider:
		var number := Label.new()
		number.custom_minimum_size.x = 90
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		control.add_sibling(number)
		control.custom_minimum_size.x -= 90
	_show_value(key)


func _show_value(key: String) -> void:
	var value: Variant = Settings.get_value(key)
	var control := _controls[key]
	if control is CheckButton:
		control.set_pressed_no_signal(value)
		control.text = "On" if value else "Off"
	elif control is HSlider:
		control.set_value_no_signal(value)
		var number := control.get_parent().get_child(-1) as Label
		number.text = "%d%%" % roundi(value * 100.0) if key.begins_with("volume") else "%.1f" % value
	elif control is OptionButton:
		control.select(CHOICES[key].find(value))


func _add_key(action: String) -> void:
	var button := Button.new()
	button.pressed.connect(_wait_for_key.bind(action))
	_keys[action] = button
	_add_row(action.capitalize(), button)


func _wait_for_key(action: String) -> void:
	_waiting = action
	_keys[action].text = "Press a key"


func _stop_waiting() -> void:
	_waiting = ""
	_on_changed("input")


## The first key, and any key of this action that also triggers others: "W (Up: also Jump)".
func _key_text(action: String) -> String:
	var text: String = Settings.key_name(action)
	var shared: PackedStringArray = []
	for code: int in _codes(action):
		var others := _keys.keys().filter(func(other: String) -> bool: return other != action and code in _codes(other))
		if others:
			var key := OS.get_keycode_string(code)
			var names := ", ".join(others.map(func(other: String) -> String: return other.capitalize()))
			shared.append(("also %s" if key == text else key + ": also %s") % names)
	return text if shared.is_empty() else "%s (%s)" % [text, "; ".join(shared)]


func _codes(action: String) -> Array:
	return InputMap.action_get_events(action).filter(func(event: InputEvent) -> bool: return event is InputEventKey) \
			.map(func(event: InputEventKey) -> int: return event.physical_keycode)
