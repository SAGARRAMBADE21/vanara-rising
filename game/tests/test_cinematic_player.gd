extends SceneTree
## The player of cinematics on a small stand-in for the world: time, events, skipping, pausing, and nothing left behind.

const CHILD := """
extends "res://cinematics/cinematics.gd"
var talking := false
func _dialogue_open() -> bool:
	return talking
"""


class Land extends Node3D:
	var info := {"places": {"hill": [10, 0, -20]}}

	func height_at(x: float, z: float) -> float:
		return x * 0.1 - z * 0.05

	func place(id: String) -> Vector3:
		var p: Array = info.places[id]
		return Vector3(p[0], height_at(p[0], p[2]), p[2])


class World extends Node3D:
	var terrain := Land.new()


class Fighter extends CharacterBody3D:
	var combatant: Node
	var control := true

	func set_control(enabled: bool) -> void:
		control = enabled

	func get_combatant() -> Node:
		return combatant


class Menu extends Node:
	var presses := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed(&"pause"):
			presses += 1


var scene := {
	"place": "hill", "yaw": 90, "event": "test_done",
	"actors": [
		{"id": "a", "model": "hanuman", "at": [0, 0, 0], "yaw": 0},
		{"id": "b", "model": "sugriva", "at": [0, 0, -4], "yaw": 180},
		{"id": "stone", "model": "not_made_yet", "at": [2, 0, 0], "yaw": 0, "prop": true},
	],
	"shots": [
		{"seconds": 1.0, "from": {"at": [0, 2, 5], "look": [0, 1, 0], "fov": 40}, "to": {"at": [4, 2, 5], "look": [0, 1, 0], "fov": 60}, "ease": "in_out", "sway": 1.0},
		{"seconds": 1.5, "from": {"at": [3, 1, 0], "look": [0, 1, 0], "fov": 50}, "to": {"at": [3, 1, 0], "look": [0, 1, -2], "fov": 50}, "ease": "linear", "sway": 0.0},
		{"seconds": 0.5, "from": {"at": [0, 5, 0], "look": [0, 0, 0], "fov": 50}, "to": {"at": [0, 6, 0], "look": [0, 0, 0], "fov": 50}},
	],
	"cues": [
		{"time": 0.2, "actor": "a", "do": "move", "to": [0, 0, -2], "seconds": 1.0},
		{"time": 0.7, "actor": "a", "do": "move", "to": [3, 1, -1], "seconds": 0.5},
		{"time": 0.7, "actor": "a", "do": "turn", "yaw": 90, "seconds": 0.0},
		{"time": 0.3, "actor": "b", "do": "look", "target": "a", "seconds": 0.2},
		{"time": 0.5, "actor": "b", "do": "hold", "anim": "pray"},
		{"time": 1.0, "actor": "b", "do": "act", "anim": "roar", "seconds": 0.5},
		{"time": 1.6, "actor": "b", "do": "release", "anim": "pray"},
		{"time": 1.0, "actor": "stone", "do": "grow", "to": 2.0, "seconds": 0.5},
	],
	"events": [
		{"time": 1.5, "music": "forest", "sfx": "bell", "at": [0, 0, 0]},
		{"time": 0.1, "mood": "dawn", "seconds": 1.0},
		{"time": 0.4, "fade": 1.0, "seconds": 0.2, "color": "#ffffff"},
		{"time": 0.8, "slow": 0.5, "seconds": 0.4},
		{"time": 1.2, "dialogue": "talk_one"},
		{"time": 2.0, "mood": "forest", "seconds": 2.0},
		{"time": 2.6, "mood": "storm", "seconds": 2.0, "shake": 0.5},
	],
}
var checks := 0
var failed := 0
var events: Node
var options: Dictionary
var script_of_child := GDScript.new()
var movie: Variant
var player := Fighter.new()
var enemy := Fighter.new()
var ghost := Fighter.new()
var view := Camera3D.new()
var log_: Array[String] = []


func _initialize() -> void:
	await process_frame
	events = root.get_node("Events")
	var settings := root.get_node("Settings")
	# Only this process's options, never the settings file.
	settings._values = settings.DEFAULTS.duplicate()
	options = settings._values
	_listen()
	var world := World.new()
	world.add_child(world.terrain)
	world.add_to_group(&"world")
	root.add_child(world)
	for body: Fighter in [player, enemy, ghost]:
		body.combatant = load("res://combat/combatant.gd").new()
		body.add_child(body.combatant)
		body.add_to_group(&"combatant")
		root.add_child(body)
	player.add_to_group(&"player")
	ghost.hide()
	root.add_child(Camera3D.new())
	root.add_child(view)
	view.make_current()
	script_of_child.source_code = CHILD
	script_of_child.reload()
	_new_movie()
	await process_frame

	_places()
	_rates()
	_fades()
	_first_picture()
	_skips()
	_holds()
	_dialogue()
	_options()
	_aborts()
	await _requests()
	await _pause()
	await _closing()
	if failed == 0:
		print("OK cinematic_player ", checks)
	quit(1 if failed else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", label)


func _listen() -> void:
	events.cinematic_started.connect(func(id: StringName) -> void: log_.append("start " + id))
	events.cinematic_finished.connect(func(id: StringName) -> void: log_.append("end " + id))
	events.story_event.connect(func(id: StringName) -> void: log_.append("story " + id))
	events.mood_requested.connect(func(id: StringName, _s: float) -> void: log_.append("mood " + id))
	events.music.connect(func(id: StringName) -> void: log_.append("music " + id))
	events.sfx.connect(func(id: StringName, _p: Vector3) -> void: log_.append("sfx " + id))
	events.dialogue_requested.connect(func(id: StringName) -> void: log_.append("talk " + id))


func _new_movie() -> void:
	movie = script_of_child.new()
	movie.set_process(false)
	root.add_child(movie)


func _start() -> void:
	log_.clear()
	movie.begin(&"test", scene)


func _clean(label: String) -> void:
	_check(movie.playing() == &"" and movie._stage == null, label + ": over")
	_check(view.current, label + ": camera")
	_check(Engine.time_scale == 1.0, label + ": time scale")
	_check(player.control and not player.combatant.immune, label + ": control")
	_check(player.visible and enemy.visible and not ghost.visible, label + ": who is seen")


func _places() -> void:
	_start()
	_check(not player.control and player.combatant.immune, "the player is still and safe")
	_check(not player.visible and not enemy.visible, "the real figures are hidden")
	_check(movie._stage.camera.current, "the camera of the scene")
	var a: Node3D = movie._stage.actor("a")
	var b: Node3D = movie._stage.actor("b")
	_check(a.global_position.is_equal_approx(Vector3(10, 2, -20)), "at the named place, on the ground")
	# A yaw of 90 degrees turns -Z to -X.
	_check(b.global_position.is_equal_approx(Vector3(6, 1.6, -20)), "turned with the scene")
	_check((-a.global_basis.z).is_equal_approx(Vector3.LEFT), "yaw of an actor")
	_check((-b.global_basis.z).is_equal_approx(Vector3.RIGHT), "yaw of the other actor")
	_check(movie._stage.camera.global_position.is_equal_approx(Vector3(15, 4.5, -20)), "camera above the ground")
	movie._stage.pose(0.6)
	_check((-a.global_basis.z).is_equal_approx(Vector3.LEFT), "walking does not turn")
	movie._stage.pose(1.3)
	_check(a.global_position.is_equal_approx(Vector3(9, 0.9 + 0.0 + 1.0 + 1.15, -23)), "second move ends in its place")
	_check((-a.global_basis.z).is_equal_approx(Vector3(0, 0, 1)), "turned at once")
	_check((-b.global_basis.z).dot(Vector3(a.position - b.position) * Vector3(1, 0, 1)) > 0.99 * (Vector3(a.position - b.position) * Vector3(1, 0, 1)).length(), "keeps looking at the other")
	movie._stage.pose(1.6)
	_check(is_equal_approx(movie._stage.actor("stone").scale.x, 2.0), "grown")
	movie.abort()
	var off_ground := scene.duplicate(true)
	off_ground.erase("place")
	off_ground.origin = [4000, 40, 0]
	off_ground.ground = false
	movie.begin(&"far", off_ground)
	_check(movie._stage.actor("b").global_position.is_equal_approx(Vector3(3996, 40, 0)), "far from the land")
	movie.abort()


func _rates() -> void:
	var expected: Array[String] = ["start test", "mood dawn", "talk talk_one", "music forest", "sfx bell", "mood forest", "mood storm", "end test", "story test_done"]
	expected.sort()
	var seen := {}
	for rate: int in [30, 60, 144]:
		_start()
		var before: int = movie._bars.get_child_count()
		var real := 0.0
		while movie.playing() != &"" and real < 10.0:
			movie.step(1.0 / rate)
			real += 1.0 / rate
			if movie._stage and movie._time >= 0.9 and not seen.has(rate):
				movie._stage.pose(1.25)
				seen[rate] = [movie._stage.actor("a").global_transform, movie._stage.actor("b").global_transform]
		# 0.4 real seconds at half speed cost 0.2 more.
		_check(absf(real - 3.2) < 0.08, "%d fps: lasts %.3f s" % [rate, real])
		_clean("%d fps" % rate)
		_check(log_.back() == "story test_done" and log_[-2] == "end test", "%d fps: the event comes last" % rate)
		var sorted := log_.duplicate()
		sorted.sort()
		_check(sorted == expected, "%d fps: every event once: %s" % [rate, log_])
		_check(movie._bars.get_child_count() == before, "%d fps: bars are used again" % rate)
	for rate: int in [60, 144]:
		for i in 2:
			_check(seen[30][i].is_equal_approx(seen[rate][i]), "same place at 30 and %d fps" % rate)


func _fades() -> void:
	var dark := scene.duplicate(true)
	dark.events = [{"time": 0, "fade": 1, "seconds": 0}, {"time": 0.05, "fade": 0, "seconds": 2}]
	for rate: int in [10, 15, 30, 60, 144]:
		movie.begin(&"dark", dark)
		for wanted: Array in [[0.0, 1.0], [0.2, 0.925], [1.0, 0.525], [2.0, 0.025]]:
			while movie._time < wanted[0] - 0.001:
				movie.step(1.0 / rate)
			# The last step may go past the moment by a part of a frame.
			var opacity: float = wanted[1] - (movie._time - wanted[0]) * 0.5
			_check(absf(movie._bars._cover.color.a - opacity) < 0.001, "%d fps: fade at %.1f s is %.3f, not %.3f" % [rate, wanted[0], movie._bars._cover.color.a, opacity])
		movie.abort()


func _first_picture() -> void:
	var dark := scene.duplicate(true)
	dark.events.append({"time": 0.0, "fade": 1.0, "seconds": 0.0})
	log_.clear()
	movie.begin(&"dark", dark)
	_check(movie._bars._cover.color.a == 1.0, "black before the first frame is drawn")
	_check(log_ == ["start dark"], "started before anything happens")
	movie.abort()
	dark.events.append({"time": 0.0, "mood": "cave", "seconds": 0.0})
	log_.clear()
	events.cinematic_started.connect(func(_id: StringName) -> void: movie.abort(), CONNECT_ONE_SHOT)
	movie.begin(&"dark", dark)
	_clean("ended by whoever heard it start")
	_check(log_ == ["start dark", "end dark"], "and nothing of it happens: %s" % [log_])


func _skips() -> void:
	for at: float in [0.0, 0.05, 0.5, 1.0, 1.7, 2.5, 2.95]:
		_start()
		while movie._time < at:
			movie.step(1.0 / 60.0)
		movie.skip()
		movie.skip()
		var label := "skip at %.2f" % at
		_clean(label)
		for once: String in ["end test", "story test_done", "talk talk_one", "music forest", "mood storm"]:
			_check(log_.count(once) == 1, "%s: %s once" % [label, once])
		_check(log_.count("sfx bell") == (1 if at > 1.5 else 0), label + ": no noise of what was skipped")
		_check(log_.filter(func(line: String) -> bool: return line.begins_with("mood")).back() == "mood storm", label + ": last mood")


func _holds() -> void:
	for action: StringName in [&"interact", &"pause"]:
		_start()
		movie.step(0.1)
		Input.action_press(action)
		for i in 7:
			movie.step(0.1)
		_check(movie.playing() != &"", "%s held 0.7 s" % action)
		Input.action_release(action)
		movie.step(0.1)
		Input.action_press(action)
		Engine.time_scale = 0.1
		for i in 7:
			movie.step(0.1)
		_check(movie.playing() != &"", "%s starts again after letting go" % action)
		movie.step(0.11)
		_clean("%s held" % action)
		_start()
		for i in 12:
			movie.step(0.1)
		_check(movie.playing() != &"", "%s held since before the scene" % action)
		Input.action_release(action)
		movie.abort()


func _dialogue() -> void:
	_start()
	movie.talking = true
	for i in 300:
		movie.step(1.0 / 30.0)
	_check(movie.playing() != &"" and not log_.has("end test"), "the last picture waits for the voice")
	movie.skip()
	_check(not player.control and player.visible and view.current, "still speaking after a skip")
	movie.talking = false
	movie.step(0.0)
	_clean("dialogue over")
	_start()
	movie.talking = true
	movie.skip()
	movie.abort()
	_clean("reloaded while still speaking")
	movie.talking = false
	_real_dialogue()


## With the game's own dialogue service: control comes back after the last voice, whatever becomes of it.
func _real_dialogue() -> void:
	var service := root.get_node("Dialogue")
	var ours: Node = movie
	movie = load("res://cinematics/cinematics.gd").new()
	movie.set_process(false)
	root.add_child(movie)
	var two := scene.duplicate(true)
	two.events = [{"time": 1.0, "dialogue": "ch1_wake"}, {"time": 1.1, "dialogue": "no_such_dialogue"}, {"time": 1.2, "dialogue": "ch1_vow"}]
	for cut_off: bool in [false, true]:
		movie.begin(&"two", two)
		movie.skip()
		movie.step(0.0)
		_check(service.active() and not player.control, "the first is speaking")
		while service._id == &"ch1_wake":
			service.advance()
		movie.step(0.0)
		_check(service._id == &"ch1_vow" and not player.control and player.combatant.immune, "the second is speaking")
		if cut_off:
			service.clear()
		while service.active():
			service.advance()
		movie.step(0.0)
		_clean("cut off" if cut_off else "both heard")
	two.events = [{"time": 1.0, "dialogue": "no_such_dialogue"}]
	movie.begin(&"none", two)
	movie.skip()
	_clean("a dialogue that never starts")
	movie.free()
	movie = ours


func _options() -> void:
	options.reduced_motion = true
	options.reduced_flash = true
	_start()
	movie._stage.shake(1.0)
	movie.step(0.0)
	var camera: Camera3D = movie._stage.camera
	var straight := camera.global_position.direction_to(movie._stage.world_point([0, 1, 0]))
	_check((-camera.global_basis.z).is_equal_approx(straight), "reduced motion holds still")
	for i in 7:
		movie.step(0.1)
	_check(movie._bars._cover.color.a == 1.0 and movie._bars._cover.color.get_luminance() < 0.4, "reduced flash is no white screen")
	movie.abort()
	options.reduced_motion = false
	options.reduced_flash = false
	_start()
	movie.step(0.7)
	_check(movie._bars._cover.color.is_equal_approx(Color.WHITE), "white")
	_check(not (-movie._stage.camera.global_basis.z).is_equal_approx(movie._stage.camera.global_position.direction_to(movie._stage.world_point([0, 1, 0]))), "sway")
	movie.abort()


func _aborts() -> void:
	_start()
	movie.step(0.5)
	enemy.hide()
	enemy.show()
	events.player_restored.emit(&"checkpoint")
	_clean("reloaded")
	_check(log_.count("end test") == 1 and not log_.has("story test_done") and not log_.has("talk talk_one"), "a reload tells no story")
	var gone := Fighter.new()
	gone.combatant = Node.new()
	gone.add_child(gone.combatant)
	gone.add_to_group(&"combatant")
	root.add_child(gone)
	_start()
	gone.free()
	movie.skip()
	_clean("a hidden enemy was removed")


func _requests() -> void:
	log_.clear()
	movie.folder = "res://tests/no_such_folder/"
	events.cinematic_requested.emit(&"nothing")
	await process_frame
	_clean("unknown id")
	_check(log_ == ["start nothing", "end nothing"], "an unknown id blocks nobody: %s" % [log_])
	log_.clear()
	var lost := scene.duplicate(true)
	lost.place = "nowhere"
	lost.events.append({"time": 0.6, "dialogue": "talk_zero"})
	movie.begin(&"lost", lost)
	_clean("unknown place")
	_check(log_ == ["start lost", "talk talk_zero", "talk talk_one", "end lost", "story test_done"], "the story goes on without the picture: %s" % [log_])
	_start()
	events.cinematic_requested.emit(&"test")
	events.cinematic_requested.emit(&"next")
	events.cinematic_requested.emit(&"next")
	await process_frame
	_check(log_.count("start next") == 0, "waits for its turn")
	movie.skip()
	await process_frame
	_check(log_.count("start test") == 1 and log_.count("start next") == 1, "then plays, once")


func _pause() -> void:
	var menu := Menu.new()
	root.add_child(menu)
	_start()
	_key(&"pause", true)
	await process_frame
	movie.step(0.2)
	_check(menu.presses == 0, "the menu waits")
	_key(&"pause", false)
	await process_frame
	await process_frame
	_check(menu.presses == 1 and movie.playing() != &"", "a tap opens the menu")
	_key(&"pause", true)
	await process_frame
	for i in 9:
		movie.step(0.1)
	_clean("pause held")
	_key(&"pause", false)
	await process_frame
	await process_frame
	_check(menu.presses == 1, "no menu after a skip")
	_key(&"pause", true)
	_key(&"pause", false)
	await process_frame
	_check(menu.presses == 2, "the menu works between scenes")

	_start()
	movie.set_process(true)
	for i in 5:
		await process_frame
	var time: float = movie._time
	_check(time > 0.0, "plays by itself")
	paused = true
	for i in 5:
		await process_frame
	_check(movie._time == time and not movie._stage.can_process(), "stands still while paused")
	Input.action_press(&"interact")
	paused = false
	for i in 3:
		await process_frame
	_check(movie._time > time and movie._hold == 0.0, "goes on, and the key of the menu does not skip")
	Input.action_release(&"interact")
	paused = true
	movie.abort()
	paused = false
	_clean("stopped while paused")


func _key(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _closing() -> void:
	await process_frame
	await process_frame
	var nodes := root.get_tree().get_node_count()
	_start()
	movie.step(1.0)
	movie.skip()
	await process_frame
	await process_frame
	_check(root.get_tree().get_node_count() == nodes, "no node left behind")
	_start()
	movie.step(0.9)
	_check(Engine.time_scale < 1.0, "slow at the moment it closes")
	var old: Node = movie
	old.free()
	_check(view.current and Engine.time_scale == 1.0 and player.control and not player.combatant.immune and player.visible, "closed in the middle")
	_check(not log_.has("story test_done"), "closing tells no story")
	_new_movie()
