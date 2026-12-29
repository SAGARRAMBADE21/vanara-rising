extends Node
## The last child of the root hears input first. While he flies, `jump` is a burst and must not also turn the page
## of the dialogue. `interact` still does. Input.is_action_just_pressed() sees the press all the same.


func _input(event: InputEvent) -> void:
	if event.is_action(&"jump"):
		get_viewport().set_input_as_handled()
