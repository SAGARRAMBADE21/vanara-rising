extends Node
## Player options and input actions. Saved in user://settings.json.

signal changed(key: String)

const PATH := "user://settings.json"
const DEFAULTS := {
	"reduced_flash": false, "reduced_motion": false, "reduced_detail": false,
	"camera_shake": true, "captions": true,
	"mouse_sensitivity": 1.0, "pad_sensitivity": 1.0, "invert_y": false,
	"volume_master": 0.9, "volume_music": 0.7, "volume_effects": 0.9,
	"volume_ambience": 0.8, "volume_voice": 1.0,
	"quality": "high",
}

## Each action: keys, mouse buttons, pad buttons, pad axes as [axis, direction].
const ACTIONS := {
	"move_forward": {"keys": [KEY_W, KEY_UP], "axes": [[JOY_AXIS_LEFT_Y, -1.0]]},
	"move_back": {"keys": [KEY_S, KEY_DOWN], "axes": [[JOY_AXIS_LEFT_Y, 1.0]]},
	"move_left": {"keys": [KEY_A, KEY_LEFT], "axes": [[JOY_AXIS_LEFT_X, -1.0]]},
	"move_right": {"keys": [KEY_D, KEY_RIGHT], "axes": [[JOY_AXIS_LEFT_X, 1.0]]},
	"look_left": {"axes": [[JOY_AXIS_RIGHT_X, -1.0]]},
	"look_right": {"axes": [[JOY_AXIS_RIGHT_X, 1.0]]},
	"look_up": {"axes": [[JOY_AXIS_RIGHT_Y, -1.0]]},
	"look_down": {"axes": [[JOY_AXIS_RIGHT_Y, 1.0]]},
	"jump": {"keys": [KEY_SPACE], "buttons": [JOY_BUTTON_A]},
	"sprint": {"keys": [KEY_SHIFT], "buttons": [JOY_BUTTON_LEFT_STICK]},
	"dodge": {"keys": [KEY_C, KEY_CTRL], "buttons": [JOY_BUTTON_B]},
	"attack_light": {"mouse": [MOUSE_BUTTON_LEFT], "buttons": [JOY_BUTTON_X]},
	"attack_heavy": {"mouse": [MOUSE_BUTTON_RIGHT], "buttons": [JOY_BUTTON_Y]},
	"guard": {"keys": [KEY_F], "buttons": [JOY_BUTTON_LEFT_SHOULDER]},
	"lock_on": {"keys": [KEY_Q], "mouse": [MOUSE_BUTTON_MIDDLE], "buttons": [JOY_BUTTON_RIGHT_STICK]},
	"interact": {"keys": [KEY_E], "buttons": [JOY_BUTTON_RIGHT_SHOULDER]},
	"focus": {"keys": [KEY_R], "buttons": [JOY_BUTTON_DPAD_UP]},
	"journal": {"keys": [KEY_J, KEY_TAB], "buttons": [JOY_BUTTON_BACK]},
	"pause": {"keys": [KEY_ESCAPE], "buttons": [JOY_BUTTON_START]},
}

var _values: Dictionary = DEFAULTS.duplicate()
var _remaps: Dictionary = {}  # action -> physical keycode


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	register_actions()


func get_value(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant) -> void:
	if not DEFAULTS.has(key) or _values.get(key) == value:
		return
	_values[key] = value
	_store()
	changed.emit(key)


func remap(action: String, keycode: int) -> void:
	if not ACTIONS.has(action):
		return
	_remaps[action] = keycode
	register_actions()
	_store()
	changed.emit("input")


func reset_remaps() -> void:
	_remaps.clear()
	register_actions()
	_store()
	changed.emit("input")


func key_name(action: String) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode)
		if event is InputEventMouseButton:
			match event.button_index:
				MOUSE_BUTTON_LEFT: return "Left mouse"
				MOUSE_BUTTON_RIGHT: return "Right mouse"
				MOUSE_BUTTON_MIDDLE: return "Middle mouse"
	return "-"


func register_actions() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action, 0.25)
		var spec: Dictionary = ACTIONS[action]
		var keys: Array = [_remaps[action]] if _remaps.has(action) else spec.get("keys", [])
		for code: int in keys:
			var key := InputEventKey.new()
			key.physical_keycode = code as Key
			InputMap.action_add_event(action, key)
		for button: int in spec.get("mouse", []):
			var mouse := InputEventMouseButton.new()
			mouse.button_index = button as MouseButton
			InputMap.action_add_event(action, mouse)
		for button: int in spec.get("buttons", []):
			var pad := InputEventJoypadButton.new()
			pad.button_index = button as JoyButton
			InputMap.action_add_event(action, pad)
		for axis: Array in spec.get("axes", []):
			var stick := InputEventJoypadMotion.new()
			stick.axis = axis[0] as JoyAxis
			stick.axis_value = axis[1]
			InputMap.action_add_event(action, stick)


func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:
		return
	var stored: Variant = data.get("values", {})
	if stored is Dictionary:
		for key: String in DEFAULTS:
			if stored.has(key) and typeof(stored[key]) == typeof(DEFAULTS[key]):
				_values[key] = stored[key]
	var keys: Variant = data.get("remaps", {})
	if keys is Dictionary:
		for action: String in keys:
			if ACTIONS.has(action) and (keys[action] is float or keys[action] is int):
				_remaps[action] = int(keys[action])


func _store() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"values": _values, "remaps": _remaps}, "\t"))
