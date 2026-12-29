extends ScrollContainer
## Adds to follow_focus: the focus ring, drawn outside the control, stays in view too.

const RING := 8.0  # also the margin around the content


func _ready() -> void:
	get_viewport().gui_focus_changed.connect(_show_ring)


func _show_ring(control: Control) -> void:
	if not is_ancestor_of(control):
		return
	# Measured from the content, which only moves to a new scroll_vertical later in the frame.
	var top := control.global_position.y - (get_child(0) as Control).global_position.y
	scroll_vertical = clampi(scroll_vertical, ceili(top + control.size.y + 2.0 * RING - size.y), floori(top))
