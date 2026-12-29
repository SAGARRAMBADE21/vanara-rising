extends RefCounted
## Godot binds no pad button to accept and cancel, so every menu calls bind() first.


static func bind() -> void:
	var buttons := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}
	for action: String in buttons:
		var event := InputEventJoypadButton.new()
		event.button_index = buttons[action]
		event.device = -1
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)
