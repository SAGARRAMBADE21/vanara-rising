class_name Cinematics
extends Node
## Plays the files of res://data/cinematics/. Their format is in docs/contracts.md.

const Stage := preload("res://cinematics/stage.gd")
const Bars := preload("res://cinematics/bars.gd")
const SKIP_SECONDS := 0.8
const SKIP_ACTIONS: Array[StringName] = [&"interact", &"pause"]
const LONGEST_STEP := 0.1

var folder := "res://data/cinematics/"

var _bars := Bars.new()
var _stage: Stage
var _playing: StringName = &""
var _queue: Array[StringName] = []
var _time := 0.0
var _events: Array = []
var _next_event := 0
var _story_event: StringName = &""
var _slow_left := 0.0
var _fade := {}
var _player: Node
var _owes_control := false
var _hidden: Array = []
var _view: Camera3D
var _hold := 0.0
var _stale: Array[StringName] = []
var _pause_down := false
var _pause_tap := false
var _replaying := false


func _ready() -> void:
	add_child(_bars)
	Events.cinematic_requested.connect(request)
	Events.player_restored.connect(func(_checkpoint: StringName) -> void: abort())
	Events.dialogue_finished.connect(_on_dialogue_finished)


func _exit_tree() -> void:
	abort()


func _notification(what: int) -> void:
	# The press that closed the pause menu is not the start of a skip.
	if what == NOTIFICATION_UNPAUSED:
		_ignore_held_keys()


func playing() -> StringName:
	return _playing


## One plays at a time. Others wait, so that no quest step loses its scene.
func request(id: StringName) -> void:
	if id == _playing or id in _queue:
		return
	_queue.append(id)
	_play_next.call_deferred()


func _play_next() -> void:
	if _playing != &"" or _queue.is_empty() or not is_inside_tree():
		return
	var id: StringName = _queue.pop_front()
	var path := folder + id + ".json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	begin(id, data if data is Dictionary else {})


func begin(id: StringName, data: Dictionary) -> void:
	_stage = Stage.new()
	add_child(_stage)
	var fault := _stage.build(data, get_tree().get_first_node_in_group(&"world"))
	if fault != "":
		push_warning("Cinematic %s can't play: %s" % [id, fault])
		_stage.queue_free()
		_stage = null
		Events.cinematic_started.emit(id)
		# The story goes on without the picture.
		for event: Dictionary in Stage.in_order(data.get("events", [])):
			if event.has("dialogue"):
				Events.dialogue_requested.emit(StringName(event.dialogue))
		Events.cinematic_finished.emit(id)
		if data.get("event", "") != "":
			Events.story_event.emit(StringName(data.event))
		_play_next.call_deferred()
		return
	_playing = id
	_time = 0.0
	_events = Stage.in_order(data.get("events", []))
	_next_event = 0
	_story_event = StringName(data.get("event", ""))
	_slow_left = 0.0
	_fade = {}
	_hold = 0.0
	_ignore_held_keys()
	Engine.time_scale = 1.0
	_owes_control = false
	_player = get_tree().get_first_node_in_group(&"player")
	_set_control(false)
	_hide_the_living()
	_view = get_viewport().get_camera_3d()
	if _view:
		_stage.camera.far = _view.far
	_stage.pose(0.0)
	_stage.camera.make_current()
	_bars.open()
	Events.camera_shake.connect(_stage.shake)
	Events.cinematic_started.emit(id)
	# What happens at 0 s belongs to the first picture, above all a black screen.
	step(0.0)


func _process(delta: float) -> void:
	# A hitch while models load must not swallow the first seconds.
	step(minf(delta / Engine.time_scale, LONGEST_STEP))


## Moves on by real seconds. `slow` stretches the scene, not the player's hold on the skip key.
func step(seconds: float) -> void:
	if _playing == &"":
		# Asked each frame, not told by a signal: one dialogue may follow another, never start or be cut off.
		if _owes_control and not _dialogue_open():
			_owes_control = false
			_set_control(true)
		return
	if _held_long_enough(seconds):
		_pause_tap = false
		skip()
		return
	_time += seconds * Engine.time_scale
	if _slow_left > 0.0:
		_slow_left -= seconds
		if _slow_left <= 0.0:
			Engine.time_scale = 1.0
	_stage.pose(_time)
	while _next_event < _events.size() and _events[_next_event].time <= _time:
		_next_event += 1
		_fire(_events[_next_event - 1])
		if _playing == &"":
			return
	if not _fade.is_empty():
		_bars.cover(_fade.color, _opacity_at(_time))
	# The last picture stays for as long as somebody is still speaking.
	if _time >= _stage.length and not _dialogue_open():
		skip()


## Ends the scene as if it had played to the end: what it would have left behind still happens, once.
func skip() -> void:
	if _playing == &"":
		return
	var id := _playing
	var left := _events.slice(_next_event)
	var story := _story_event
	_restore()
	var last := {}
	for i in left.size():
		for key: String in ["mood", "music"]:
			if left[i].has(key):
				last[key] = i
	for i in left.size():
		if last.get("mood", -1) == i:
			Events.mood_requested.emit(StringName(left[i].mood), 0.0)
		if last.get("music", -1) == i:
			Events.music.emit(StringName(left[i].music))
		if left[i].has("dialogue"):
			Events.dialogue_requested.emit(StringName(left[i].dialogue))
	_owes_control = _dialogue_open()
	if not _owes_control:
		_set_control(true)
	Events.cinematic_finished.emit(id)
	if story != &"":
		Events.story_event.emit(story)
	_play_next.call_deferred()


## Ends the scene without its story event: the game is being reloaded or closed.
func abort() -> void:
	_queue.clear()
	if _owes_control:
		_owes_control = false
		_set_control(true)
	if _playing == &"":
		return
	var id := _playing
	_restore()
	_set_control(true)
	Events.cinematic_finished.emit(id)


func _restore() -> void:
	_playing = &""
	Engine.time_scale = 1.0
	Events.camera_shake.disconnect(_stage.shake)
	# Somebody else may have taken the view on purpose. When the whole scene leaves the tree, the engine has already picked any camera.
	var ours := _stage.camera
	if is_instance_valid(_view) and _view.is_inside_tree() and (ours.current or not ours.is_inside_tree()):
		_view.make_current()
	_view = null
	for node: Variant in _hidden:
		if is_instance_valid(node):
			node.show()
	_hidden.clear()
	_stage.hide()
	_stage.queue_free()
	_stage = null
	_events = []
	_bars.close()


func _set_control(enabled: bool) -> void:
	if not is_instance_valid(_player):
		return
	if _player.has_method(&"set_control"):
		_player.set_control(enabled)
	if _player.has_method(&"get_combatant"):
		var combatant: Node = _player.get_combatant()
		if is_instance_valid(combatant):
			combatant.immune = not enabled


## The scene has its own Hanuman, Sugriva and Vali, so the real ones leave the picture.
func _hide_the_living() -> void:
	for group: StringName in [&"player", &"combatant", &"hidden_in_cinematics"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node3D and node.visible:
				node.hide()
				_hidden.append(node)


func _dialogue_open() -> bool:
	return Dialogue.has_method(&"active") and Dialogue.call(&"active")


func _on_dialogue_finished(_id: StringName) -> void:
	# Whoever freezes the player for a dialogue lets go now. The scene still needs the player still.
	if _playing != &"":
		_keep_control.call_deferred()


func _keep_control() -> void:
	if _playing != &"":
		_set_control(false)


func _fire(event: Dictionary) -> void:
	var seconds := float(event.get("seconds", 1.0))
	if event.has("fade"):
		var color := Color(String(event.get("color", "#000000")))
		if Settings.get_value("reduced_flash") and color.get_luminance() > 0.4:
			color = color.darkened(0.6)
		_fade = {"from": _opacity_at(event.time), "to": float(event.fade), "start": float(event.time), "seconds": seconds, "color": color}
	if event.has("slow"):
		Engine.time_scale = clampf(event.slow, 0.05, 2.0)
		_slow_left = seconds
	if event.has("effect"):
		_stage.effect(event, seconds)
	if event.has("sfx"):
		Events.sfx.emit(StringName(event.sfx), _stage.world_point(event.at) if event.has("at") else _stage.camera.global_position)
	if event.has("shake"):
		Events.camera_shake.emit(float(event.shake))
	if event.has("mood"):
		Events.mood_requested.emit(StringName(event.mood), seconds)
	if event.has("music"):
		Events.music.emit(StringName(event.music))
	if event.has("dialogue"):
		Events.dialogue_requested.emit(StringName(event.dialogue))


func _opacity_at(time: float) -> float:
	if _fade.is_empty():
		return 0.0
	var done := clampf((time - _fade.start) / _fade.seconds, 0.0, 1.0) if _fade.seconds > 0.0 else 1.0
	return lerpf(_fade.from, _fade.to, done)


func _ignore_held_keys() -> void:
	_pause_down = false
	_stale.clear()
	for action in SKIP_ACTIONS:
		if Input.is_action_pressed(action):
			_stale.append(action)


func _held_long_enough(seconds: float) -> bool:
	var held := false
	for action in SKIP_ACTIONS:
		if not Input.is_action_pressed(action):
			_stale.erase(action)
		elif action not in _stale:
			held = true
	_hold = _hold + seconds if held else 0.0
	_bars.hint(_hold / SKIP_SECONDS)
	return _hold >= SKIP_SECONDS


## A hold on pause skips and a tap opens the menu, so the press is kept back until it is clear which it is.
func _input(event: InputEvent) -> void:
	if _replaying or not event.is_action(&"pause"):
		return
	if event.is_action_pressed(&"pause"):
		if _playing == &"":
			return
		_pause_down = true
		_pause_tap = true
	elif not _pause_down:
		return
	elif event.is_action_released(&"pause"):
		_pause_down = false
		if _pause_tap:
			_tap_pause.call_deferred()
	get_viewport().set_input_as_handled()


func _tap_pause() -> void:
	_replaying = true
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"pause"
		event.pressed = pressed
		get_viewport().push_input(event)
	_replaying = false
