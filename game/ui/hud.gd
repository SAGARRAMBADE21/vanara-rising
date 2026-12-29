extends CanvasLayer

const UI := preload("res://ui/theme.gd")
const FADE_TIME := 0.5

@onready var overlay: Control = $Overlay
@onready var objective: Label = $Overlay/Objective
@onready var prompt: Label = $Overlay/Prompt
@onready var boss: Label = $Overlay/Boss

var health := 1.0
var stamina := 1.0
var prana := 0.0
var charge := 0.0
var boss_fraction := 1.0
var boss_id: StringName
var focus_id: StringName
var prompt_text := ""
var zone: StringName
var remaining: Dictionary[Label, float] = {}
var marker := Vector3.ZERO
var marker_shown := false
var locked: Node3D
var warnings: Array[Dictionary] = []


func _ready() -> void:
	overlay.theme = UI.build()
	overlay.draw.connect(_draw_overlay)
	overlay.resized.connect(overlay.queue_redraw)
	var side := UI.panel()
	side.set_border_width_all(0)
	side.border_width_right = 4
	objective.add_theme_stylebox_override("normal", side)
	prompt.add_theme_stylebox_override("normal", UI.panel())
	var rule := UI.panel(Color("#1b1411bb"))
	rule.set_border_width_all(0)
	rule.border_width_bottom = 2
	$Overlay/Zone.add_theme_stylebox_override("normal", rule)
	Events.player_health.connect(_meter.bind(&"health"))
	Events.player_stamina.connect(_meter.bind(&"stamina"))
	Events.player_prana.connect(_meter.bind(&"prana"))
	Events.player_leap_charge.connect(_leap)
	Events.quest_step_changed.connect(_step)
	Events.zone_entered.connect(_enter_zone)
	Events.toast.connect(func(text: String): _show_for($Overlay/Toast, text, 3.0))
	Events.interact_focus.connect(_focus)
	Events.interact_blur.connect(_blur)
	Settings.changed.connect(_refresh_key)
	Events.boss_shown.connect(_boss_shown)
	Events.boss_health.connect(_meter.bind(&"boss_fraction"))
	Events.boss_hidden.connect(_boss_hidden)
	Events.marker_changed.connect(_marker_changed)
	Events.lock_changed.connect(_lock_changed)
	Events.telegraph.connect(_telegraph)
	var dialogue := get_node_or_null("/root/Dialogue")
	if dialogue and dialogue.has_signal("line_shown") and dialogue.has_signal("closed"):
		dialogue.connect("line_shown", _hide_overlay)
		dialogue.connect("closed", _restore_overlay)
		if dialogue.has_method("active") and dialogue.call("active"):
			overlay.hide()
	var quests := get_node_or_null("/root/Quests")
	if quests and quests.has_method("current"):
		var current: Dictionary = quests.call("current")
		_show_for(objective, current.get("text", ""), 6.0)


func _hide_overlay(_speaker: StringName, _text: String, _mood: StringName) -> void:
	overlay.hide()


func _restore_overlay(_id: StringName) -> void:
	overlay.show()


func _meter(now: float, most: float, property: StringName) -> void:
	set(property, clampf(now / most, 0.0, 1.0) if most > 0 else 0.0)
	overlay.queue_redraw()


func _leap(amount: float) -> void:
	charge = clampf(amount, 0.0, 1.0)
	overlay.queue_redraw()


func _focus(id: StringName, text: String) -> void:
	focus_id = id
	prompt_text = text
	_refresh_key("input")
	prompt.show()


func _refresh_key(key: String) -> void:
	if key == "input":
		prompt.text = "[ %s ]    %s" % [Settings.key_name("interact"), prompt_text]
		prompt.reset_size()


func _blur(id: StringName) -> void:
	if id == focus_id:
		prompt.hide()


func _boss_shown(id: StringName, title: String) -> void:
	boss_id = id
	boss.text = title
	boss_fraction = 1.0
	boss.show()
	overlay.queue_redraw()


func _boss_hidden(id: StringName) -> void:
	if id == boss_id:
		boss.hide()
		overlay.queue_redraw()


func _step(_chapter: StringName, _id: StringName, text: String) -> void:
	_show_for(objective, text, 6.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("journal"):
		_show_for(objective, objective.text, 6.0)


func _enter_zone(id: StringName) -> void:
	if zone != id:
		zone = id
		_show_for($Overlay/Zone, String(id).capitalize(), 3.5)


func _show_for(label: Label, text: String, seconds: float) -> void:
	label.text = text
	label.modulate.a = 1.0
	label.visible = not text.is_empty()
	if label == $Overlay/Zone:
		label.reset_size()
	else:
		label.size.y = 0
	remaining[label] = seconds + FADE_TIME


func _marker_changed(position: Vector3, shown: bool) -> void:
	marker = position
	marker_shown = shown
	overlay.queue_redraw()


func _lock_changed(target: Node3D) -> void:
	if is_instance_valid(locked):
		locked.tree_exiting.disconnect(_unlock)
	locked = target
	if locked:
		locked.tree_exiting.connect(_unlock)
	overlay.queue_redraw()


func _unlock() -> void:
	_lock_changed(null)


func _telegraph(actor: Node3D, seconds: float, heavy: bool) -> void:
	if is_instance_valid(actor) and seconds > 0:
		warnings.append({"actor": actor, "time": seconds, "heavy": heavy})


func _process(delta: float) -> void:
	if overlay.visible:
		for label: Label in remaining.keys():
			remaining[label] -= delta
			label.modulate.a = clampf(remaining[label] / FADE_TIME, 0.0, 1.0)
			if remaining[label] <= 0:
				label.hide()
				remaining.erase(label)
	if marker_shown or locked != null or not warnings.is_empty():
		overlay.queue_redraw()
	for i in range(warnings.size() - 1, -1, -1):
		var warning := warnings[i]
		warning.time -= delta
		if warning.time <= 0 or not is_instance_valid(warning.actor) or not warning.actor.is_inside_tree():
			warnings.remove_at(i)


func _draw_overlay() -> void:
	var origin := Vector2(66, overlay.size.y - 98)
	_bar(origin, 290, health, UI.SAFFRON)
	_bar(origin + Vector2(0, 18), 236, stamina, UI.BRASS)
	for i in 3:
		_lamp(origin + Vector2(16 + i * 42, -19), clampf(prana * 3 - i, 0, 1))
	if charge > 0:
		var center := overlay.size * 0.5 + Vector2(0, 78)
		overlay.draw_circle(center, 29, UI.GROUND, false, 8, true)
		overlay.draw_arc(center, 29, -PI / 2, -PI / 2 + TAU * charge, 64, UI.BRASS, 4, true)
	if boss.visible:
		_bar(Vector2(overlay.size.x * 0.35, 106), overlay.size.x * 0.3, boss_fraction, UI.SAFFRON)
	var camera := get_viewport().get_camera_3d()
	if camera:
		_draw_targets(camera)


func _bar(start: Vector2, width: float, amount: float, color: Color) -> void:
	var end := start + Vector2(width, 0)
	overlay.draw_line(start - Vector2(2, 0), end + Vector2(2, 0), UI.GROUND, 12)
	overlay.draw_line(start, end, Color("#705040"), 6)
	if amount > 0:
		overlay.draw_line(start, start.lerp(end, amount), color, 6)
	overlay.draw_polyline(PackedVector2Array([end + Vector2(3, -6), end + Vector2(9, 0),
			end + Vector2(3, 6)]), UI.BRASS, 2, true)


func _lamp(at: Vector2, amount: float) -> void:
	overlay.draw_arc(at - Vector2(0, 12), 16, PI / 6, 5 * PI / 6, 18, UI.GROUND, 7, true)
	overlay.draw_arc(at - Vector2(0, 12), 16, PI / 6, 5 * PI / 6, 18, UI.BRASS, 3, true)
	var flame := PackedVector2Array([at, at + Vector2(-8, -7), at + Vector2(-7, -15),
			at + Vector2(3, -29), at + Vector2(4, -19), at + Vector2(9, -10),
			at + Vector2(7, -4), at])
	overlay.draw_colored_polygon(flame, UI.GROUND.lerp(UI.SAFFRON, amount))
	overlay.draw_polyline(flame, UI.BRASS, 1.5, true)
	if amount > 0:
		overlay.draw_circle(at + Vector2(0, -8), 4 * amount, UI.PARCHMENT, true, -1, true)


# Project in camera space so a target behind the camera doesn't swap left and right.
func _edge(camera: Camera3D, point: Vector3, margin: float) -> Vector2:
	var local := camera.to_local(point)
	var direction := Vector2(local.x, -local.y)
	if direction.is_zero_approx():
		direction = Vector2.DOWN if local.z >= 0 else Vector2.UP
	var center := overlay.size * 0.5
	var scale := direction / (center - Vector2.ONE * margin)
	return center + direction / maxf(absf(scale.x), absf(scale.y))


func _in_view(camera: Camera3D, point: Vector3) -> bool:
	return not camera.is_position_behind(point) and Rect2(Vector2.ZERO, overlay.size).has_point(
			camera.unproject_position(point))


func _distance_center(at: Vector2) -> Vector2:
	var center := at
	center.x += 70 if at.x < overlay.size.x * 0.5 else -70
	var bounds := Rect2(center - Vector2(60, 18), Vector2(120, 36))
	var bars := Rect2(62, overlay.size.y - 150, 310, 80)
	if bounds.intersects(bars):
		center.y = bars.position.y - 24 if at.y < bars.get_center().y else bars.end.y + 24
	var box := objective.get_rect()
	if objective.visible and bounds.intersects(box):
		center.y = box.position.y - 24 if at.y < box.get_center().y else box.end.y + 24
	return center


func _draw_targets(camera: Camera3D) -> void:
	if marker_shown:
		var at := _edge(camera, marker, 30)
		var distance := roundi(camera.global_position.distance_to(marker))
		var diamond := PackedVector2Array([at + Vector2.UP * 15, at + Vector2.RIGHT * 10,
				at + Vector2.DOWN * 15, at + Vector2.LEFT * 10, at + Vector2.UP * 15])
		overlay.draw_colored_polygon(diamond, UI.GROUND)
		overlay.draw_polyline(diamond, UI.BRASS, 3, true)
		var text_at := _distance_center(at)
		var font := overlay.get_theme_default_font()
		var text := "%d m" % distance
		overlay.draw_string_outline(font, text_at + Vector2(-60, 8), text,
				HORIZONTAL_ALIGNMENT_CENTER, 120, 22, 5, UI.GROUND)
		overlay.draw_string(font, text_at + Vector2(-60, 8), text,
				HORIZONTAL_ALIGNMENT_CENTER, 120, 22, UI.PARCHMENT)
	if is_instance_valid(locked) and locked.is_inside_tree():
		var target := locked.global_position + Vector3.UP
		if _in_view(camera, target):
			var at := camera.unproject_position(target)
			overlay.draw_circle(at, 21, UI.GROUND, false, 7, true)
			overlay.draw_circle(at, 21, UI.PARCHMENT, false, 3, true)
	for warning in warnings:
		if not is_instance_valid(warning.actor):
			continue
		var actor: Node3D = warning.actor
		if not actor.is_inside_tree():
			continue
		var point := actor.global_position + Vector3.UP
		if _in_view(camera, point):
			continue
		var at := _edge(camera, point, 30)
		if marker_shown and at.distance_to(_edge(camera, marker, 30)) < 42:
			at = _edge(camera, point, 78)
		overlay.draw_circle(at, 20, UI.GROUND, true, -1, true)
		overlay.draw_circle(at, 20, UI.SAFFRON, false, 4, true)
		if warning.heavy:
			overlay.draw_circle(at, 26, UI.PARCHMENT, false, 2, true)
		overlay.draw_line(at + Vector2(0, -11), at + Vector2(0, 3), UI.PARCHMENT, 4)
		overlay.draw_circle(at + Vector2(0, 10), 2.5, UI.PARCHMENT)
