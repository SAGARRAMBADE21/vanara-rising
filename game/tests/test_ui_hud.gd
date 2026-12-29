extends SceneTree

var checks := 0
var failed := false


class FakeQuests extends Node:
	func current() -> Dictionary:
		return {"text": "Visit the offering"}


func _initialize() -> void:
	await process_frame
	var events := root.get_node("Events")
	var settings := root.get_node("Settings")
	var quests := root.get_node("Quests")
	quests.name = "OriginalQuests"
	var fake := FakeQuests.new()
	fake.name = "Quests"
	root.add_child(fake)
	var hud: Variant = load("res://ui/hud.tscn").instantiate()
	root.add_child(hud)
	await process_frame
	_check(hud.objective.text == "Visit the offering", "load active quest")
	events.quest_step_changed.emit(&"ch1_river", &"pray", "Offer water")
	_check(hud.objective.visible and hud.objective.text == "Offer water", "objective")
	hud._process(6.0)
	_check(hud.objective.modulate.a == 1, "six seconds")
	hud._process(0.25)
	_check(is_equal_approx(hud.objective.modulate.a, 0.5), "objective fading")
	hud._process(0.25)
	_check(not hud.objective.visible, "objective faded")
	for action: StringName in [&"journal", &"pause"]:
		var press := InputEventAction.new()
		press.action = action
		press.pressed = true
		root.push_input(press)
	_check(not hud.objective.visible, "journal and pause leave the faded objective hidden")
	events.zone_entered.emit(&"pampa_river")
	events.toast.emit("Offering made")
	var zone: Label = hud.get_node("Overlay/Zone")
	var toast: Label = hud.get_node("Overlay/Toast")
	_check(zone.visible and zone.text == "Pampa River" and toast.visible, "zone and toast")
	hud._process(4.1)
	events.zone_entered.emit(&"pampa_river")
	_check(not zone.visible and not toast.visible, "no repeat")
	events.zone_entered.emit(&"kishkindha")
	_check(zone.visible and zone.text == "Kishkindha", "new zone")

	events.interact_focus.emit(&"offering", "Offer water")
	_check(hud.prompt.visible and settings.key_name("interact") in hud.prompt.text, "prompt")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_Z
	InputMap.action_erase_events("interact")
	InputMap.action_add_event("interact", key)
	settings.changed.emit("input")
	_check("Z" in hud.prompt.text and "Offer water" in hud.prompt.text, "live remap")
	settings.register_actions()
	events.interact_blur.emit(&"other")
	_check(hud.prompt.visible, "stale blur")
	events.interact_blur.emit(&"offering")
	_check(not hud.prompt.visible, "blur")
	events.player_health.emit(10, 20)
	events.player_stamina.emit(12, 16)
	events.player_prana.emit(2, 3)
	events.player_leap_charge.emit(0.4)
	_check(hud.health == 0.5 and hud.stamina == 0.75, "bars")
	_check(is_equal_approx(hud.prana * 3, 2) and is_equal_approx(hud.charge, 0.4), "lamps and leap")
	events.boss_shown.emit(&"vali", "Vali")
	events.boss_health.emit(15, 60)
	events.boss_hidden.emit(&"watcher")
	_check(hud.boss.visible and hud.boss.text == "Vali" and hud.boss_fraction == 0.25, "boss")

	var camera := Camera3D.new()
	root.add_child(camera)
	var actor := Node3D.new()
	root.add_child(actor)
	actor.position = Vector3(0, -1, -5)
	events.lock_changed.emit(actor)
	events.marker_changed.emit(Vector3(20, 0, 10), true)
	events.telegraph.emit(actor, 3.0, true)
	await process_frame
	_check(hud.locked == actor and hud._in_view(camera, actor.position), "visible lock")
	_check(hud.marker_shown and hud._edge(camera, hud.marker, 48).x == hud.overlay.size.x - 48,
			"behind camera right edge")
	_check(hud._edge(camera, Vector3(0, 0, 1), 30).y == hud.overlay.size.y - 30, "directly behind")
	events.quest_step_changed.emit(&"ch1_river", &"pray", "Offer water to the rising sun")
	await process_frame
	_check_markers(hud, camera)
	actor.position.z = 5
	await process_frame
	_check(not hud._in_view(camera, actor.position) and hud.warnings[0].heavy, "offscreen warning")
	events.telegraph.emit(actor, 0.3, false)
	hud._process(0.4)
	_check(hud.warnings.size() == 1, "independent attack timers")
	actor.free()
	await process_frame
	await process_frame
	_check(hud.warnings.is_empty() and not is_instance_valid(hud.locked), "despawned actor")
	events.marker_changed.emit(Vector3.ZERO, false)
	events.boss_hidden.emit(&"vali")
	events.player_leap_charge.emit(0)
	_check(not hud.marker_shown and not hud.boss.visible and hud.charge == 0, "clear indicators")
	camera.free()
	hud.free()
	fake.free()
	quests.name = "Quests"
	if not failed:
		print("OK ui_hud ", checks)
	quit(int(failed))


func _check_markers(hud: Variant, camera: Camera3D) -> void:
	camera.position.y = 3
	camera.rotation_degrees.x = -15
	var bars := Rect2(66, hud.overlay.size.y - 146, 300, 73)
	var screen := Rect2(Vector2.ZERO, hud.overlay.size)
	var overlaps := 0
	for degree in 360:
		var angle := deg_to_rad(degree)
		for height in [0, 25]:
			var point := Vector3(sin(angle) * 60, height, -cos(angle) * 60)
			var center: Vector2 = hud._distance_center(hud._edge(camera, point, 30))
			var text := Rect2(center - Vector2(60, 18), Vector2(120, 36))
			if text.intersects(bars) or text.intersects(hud.objective.get_rect()) or not screen.encloses(text):
				overlaps += 1
	_check(overlaps == 0, "distance label overlaps at %d of 720 bearings" % overlaps)
	camera.transform = Transform3D.IDENTITY


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ", what)
		failed = true
