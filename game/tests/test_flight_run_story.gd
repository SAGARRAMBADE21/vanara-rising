extends SceneTree
## Moods, dialogue, input, pause, focus, and that he gives everything back, with the real quests and the real dialogue view.

var events: Node
var dialogue: Node
var quests: Node
var settings: Node
var player: Node3D
var rig: Camera3D
var world := Node3D.new()
var flight: Node3D
var hazards: Node3D
var moods: Array[StringName] = []
var lines: Array[String] = []
var ends: Array[StringName] = []
var sounds: Array[StringName] = []
var checks := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	events = root.get_node("Events")
	dialogue = root.get_node("Dialogue")
	quests = root.get_node("Quests")
	settings = root.get_node("Settings")
	settings._values = settings.DEFAULTS.duplicate()
	# The end of the chapter saves of its own accord.
	root.get_node("Save").folder = "user://test_flight_%d" % OS.get_process_id()
	events.mood_requested.connect(func(id: StringName, _s: float) -> void: moods.append(id))
	events.story_event.connect(func(id: StringName) -> void: ends.append(id))
	events.sfx.connect(func(id: StringName, _at: Vector3) -> void: sounds.append(id))
	dialogue.line_shown.connect(func(_who: String, text: String, _mood: String) -> void: lines.append(text))
	root.add_child(world)
	rig = Camera3D.new()
	player = load("res://tests/fixtures/flight/player.gd").new()
	player.add_child(rig)
	world.add_child(player)
	world.add_child(load("res://ui/dialogue_view.tscn").instantiate())
	rig.make_current()

	await _story()
	await _input()
	await _pause_and_focus()
	await _effects()
	await _stopped()
	_remove_saves()
	if failed == 0:
		print("OK flight_run_story ", checks)
	quit(1 if failed else 0)


func _start(by_hand := true) -> void:
	moods.clear()
	lines.clear()
	ends.clear()
	sounds.clear()
	player.global_position = Vector3(480, 197, 606)
	player.rotation.y = 0.7
	flight = load("res://flight/flight.gd").new()
	flight.set_physics_process(not by_hand)
	hazards = load("res://tests/fixtures/flight/hazards.gd").new()
	flight.hazards = hazards
	world.add_child(flight)
	flight.begin(player)


func _fly_to(distance: float, diving := false) -> void:
	while is_instance_valid(flight) and flight.distance < distance and ends.is_empty():
		flight.step(1.0 / 60.0, Vector2.ZERO, diving)


func _story() -> void:
	var spoken: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogue/ch7_leap.json")).ch7_visions
	quests.jump_to("ch7_leap", "flight")
	_check(dialogue.active(), "the quest has opened the visions")
	_start()
	_check(flight.get_node("Body").global_position.is_equal_approx(Vector3(486, 420, 700)), "begins above Mahendra")
	_check(not player.control and not player.visible, "the player is held")
	_check(root.get_viewport().get_camera_3d() != rig, "the flight has the camera")
	flight.step(1.0 / 60.0, Vector2.ZERO, false)
	_check(moods == [&"storm"], "the storm comes after the clouds of the quest: %s" % [moods])
	_check(not dialogue.active(), "no golden clouds are spoken of in the storm")
	_fly_to(2400.0)
	_check(lines.is_empty() and moods == [&"storm", &"clouds"], "into the light")
	_fly_to(2500.0)
	_check(lines == [spoken[0].text], "the first line in the light")
	_fly_to(6050.0)
	_check(lines.size() == 3 and moods == [&"storm", &"clouds", &"storm"], "half the visions before the night")
	_fly_to(6150.0)
	_check(lines.back() == spoken[3].text, "the night is spoken of in the night")
	_check(flight._mountain.visible == false, "no mountain yet")
	_fly_to(7000.0)
	_check(flight._mountain.visible, "he carries the mountain")
	_fly_to(8440.0)
	_check(dialogue.active() and lines.size() == spoken.size(), "every line is spoken")
	_fly_to(8460.0)
	_check(not dialogue.active(), "the visions are over before the shore")
	_check(moods == [&"storm", &"clouds", &"storm", &"clouds"] and not flight._mountain.visible, "four moods, and his hand is empty")
	_fly_to(20000.0)
	_check(ends == [&"flight_done"], "flight_done once")
	_check(quests.progress().finished and dialogue.active() and lines.back().begins_with("Ahead the clouds open"), "the quest goes on to its last words")
	await process_frame
	await process_frame
	_check(is_instance_valid(flight) and not player.control, "he waits before the shore while they are spoken")
	flight.set_physics_process(true)
	for i in 30:
		await physics_frame
	_check(flight.distance > flight.course.length() and flight.get_node("Body").global_position.y > 100.0, "gliding out")
	while dialogue.active():
		dialogue.advance()
	_check(player.control and player.visible and root.get_viewport().get_camera_3d() == rig, "then everything is given back")
	_check(player.global_position.is_equal_approx(Vector3(480, 197, 606)) and is_equal_approx(player.yaw, 0.7), "on firm ground")
	await process_frame
	await process_frame
	_check(not is_instance_valid(flight) and root.get_children().all(func(n: Node) -> bool: return not n.name.contains("JumpGuard") and n.get_script() != load("res://flight/jump_guard.gd")), "nothing is left in the tree")


func _press(action: StringName, down := true) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	event.strength = 1.0 if down else 0.0
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tick(count := 1) -> void:
	for i in count:
		await physics_frame


func _input() -> void:
	_start(false)
	await _tick(2)
	_press(&"move_right")
	_press(&"move_forward")
	_press(&"sprint")
	await _tick(45)
	_check(flight.offset.x > 10.0 and flight.offset.y > 5.0, "steers to the right and up: %s" % flight.offset)
	_check(flight.speed > 76.0, "sprint is faster: %.1f" % flight.speed)
	_press(&"move_right", false)
	_press(&"move_forward", false)
	_press(&"sprint", false)
	await _tick(90)
	flight.set_physics_process(false)
	_fly_to(2500.0)
	_check(dialogue.active() and lines.size() == 1, "a line is open")
	flight.set_physics_process(true)
	await _tick(3)
	var before: float = flight.speed
	for i in 3:
		_press(&"jump")
		await _tick(3)
		_press(&"jump", false)
		await _tick(3)
	_check(flight.speed > before + 8.0, "jump is a burst: %.1f, then %.1f" % [before, flight.speed])
	_check(hazards.actions == [&"jump", &"jump", &"jump"], "the hazards hear each press once")
	_check(sounds.count(&"leap") == 1, "one burst at a time")
	_check(dialogue.active() and lines.size() == 1, "jump does not turn the page while he flies")
	_press(&"interact")
	_press(&"interact", false)
	_press(&"interact")
	_press(&"interact", false)
	_check(lines.size() == 2, "interact still does")
	_press(&"dodge")
	await _tick(3)
	_press(&"dodge", false)
	_check(hazards.actions.back() == &"dodge" and flight._roll > 0.0, "dodge is a roll")
	world.remove_child(flight)
	flight.free()
	dialogue.clear()


func _pause_and_focus() -> void:
	_start(false)
	await _tick(5)
	paused = true
	await _tick(2)
	var at: float = flight.distance
	await _tick(10)
	_check(flight.distance == at and hazards.steps > 0, "pause holds him still")
	_press(&"jump")
	_press(&"jump", false)
	paused = false
	await _tick(3)
	_check(flight.distance > at and hazards.actions.is_empty(), "and lets him go on")
	_press(&"move_left")
	await _tick(20)
	_check(flight.offset.x < -2.0, "steering to the left")
	flight.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _tick(60)
	var held: float = flight.offset.x
	at = flight.distance
	await _tick(20)
	_check(is_equal_approx(snappedf(flight.offset.x, 0.1), snappedf(held, 0.1)) and flight.distance > at, "without focus he glides straight on")
	flight.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _tick(20)
	_check(flight.offset.x < held - 2.0, "with focus he steers again")
	_press(&"move_left", false)
	flight.free()


func _effects() -> void:
	_start()
	_fly_to(300.0)
	hazards.boosted.emit(10.0)
	_check(is_equal_approx(flight.speed, 80.0), "a boost is in metres per second")
	hazards.struck.emit(0.2, 0.5)
	_check(is_equal_approx(flight.speed, 64.0), "a blow takes a part of the speed")
	hazards.struck.emit(1.0, 0.5)
	_check(flight.speed == 55.0, "but never all of it")
	hazards.boosted.emit(500.0)
	_check(flight.speed == 95.0, "and there is a highest speed")
	_fly_to(430.0)
	var was: float = flight.offset.y
	for i in 20:
		hazards.held.emit(0.5, Vector2(0, -20))
		flight.step(1.0 / 60.0, Vector2.ZERO, false)
	_check(flight.offset.y < was - 3.0, "what holds him pulls him down")
	was = flight.offset.y
	for i in 120:
		flight.step(1.0 / 60.0, Vector2.ZERO, false)
	_check(absf(flight._drift.y) < 0.1 and flight.speed > 65.0, "and once it lets go it is over")
	hazards.mainaka_touched.emit()
	_check(flight.speed > 77.0, "Mainaka gives him strength")
	flight.free()

	# Every ring and every current can be reached by steering to it.
	_start()
	sounds.clear()
	var rings: Node3D = flight._rings
	while ends.is_empty():
		var goal := Vector2.ZERO
		for spot: Vector3 in rings.spots:
			if spot.z > flight.distance:
				goal = Vector2(spot.x, spot.y)
				break
		flight.step(1.0 / 60.0, ((goal - flight.offset) * 0.2).limit_length(), false)
	_check(sounds.count(&"bell") == rings.spots.size(), "%d of %d rings" % [sounds.count(&"bell"), rings.spots.size()])
	await process_frame
	var currents: Node3D = load("res://flight/wind_currents.gd").new()
	for stream: Vector2i in currents.STREAMS:
		var middle: Vector2 = currents.middle_at(stream.x + 50.0)
		_check(currents.carries(stream.x + 50.0, middle) and not currents.carries(stream.x + 50.0, middle + Vector2(12, 0)) \
				and not currents.carries(stream.x - 1.0, middle), "the current at %d" % stream.x)
		_check(absf(middle.x) < 45.0 and absf(middle.y) < 28.0, "is within reach")
	currents.free()


## The menu, a load or a respawn can end the flight in the middle.
func _stopped() -> void:
	await process_frame
	_start()
	_fly_to(1000.0)
	flight.free()
	_check(player.control and player.visible and root.get_viewport().get_camera_3d() == rig and ends.is_empty(), "freed on the way: all is given back, the story does not go on")
	_check(player.global_position.is_equal_approx(Vector3(480, 197, 606)), "freed on the way: back on the peak")
	_start()
	_fly_to(1000.0)
	player.teleport(Vector3(1, 2, 3), 0.0)
	events.player_restored.emit(&"mahendra_peak")
	_check(player.control and player.global_position == Vector3(1, 2, 3) and ends.is_empty(), "restored on the way: stays at the checkpoint")
	await process_frame
	await process_frame
	_check(not is_instance_valid(flight), "restored on the way: the flight is gone")
	_start(false)
	await _tick(3)
	player.free()
	await _tick(3)
	_check(not is_instance_valid(flight), "a flight without a player ends")


func _remove_saves() -> void:
	var folder: String = root.get_node("Save").folder
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)
