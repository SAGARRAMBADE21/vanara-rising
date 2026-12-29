class_name Flight
extends Node3D
## Hanuman over the ocean. begin() takes the player over, and whatever happens on the way, he arrives.

signal finished

const Course := preload("res://flight/flight_course.gd")
const View := preload("res://flight/flight_camera.gd")
const JumpGuard := preload("res://flight/jump_guard.gd")
const Rings := preload("res://flight/rings.gd")
const WindCurrents := preload("res://flight/wind_currents.gd")
const CloudSea := preload("res://flight/cloud_sea.gd")
const Geese := preload("res://flight/geese.gd")
const HerbMountain := preload("res://flight/herb_mountain.gd")
const FarShore := preload("res://flight/far_shore.gd")
const StreakLook := preload("res://flight/looks/streak_look.gd")
const CloudBurstLook := preload("res://flight/looks/cloud_burst_look.gd")
const HAZARDS := "res://flight/flight_hazards.gd"

# Metres per second along the way. At the slowest, all of it takes just under three minutes.
const SLOWEST := 55.0
const FASTEST := 95.0
const CALM := 70.0
const DIVING := 86.0
const RING_GAIN := 14.0
const BURST_GAIN := 16.0
const TOUCH_GAIN := 12.0
const WIND_GAIN := 16.0
const PACE := 0.8  # how fast the speed comes back to what he aims for, per second

const STEERING := Vector2(40.0, 27.0)
const SINKING := 6.0  # a dive loses height
const AGILITY := 4.5
const ROLL_PUSH := 45.0
const ROLL_SECONDS := 0.6
const BURST_WAIT := 2.5

const MOODS := {
	&"storm": [&"storm", 1.0], &"light": [&"clouds", 5.0], &"vision": [&"storm", 3.0], &"shore": [&"clouds", 5.0],
}
const VISIONS := &"ch7_visions"
## Where each line of the visions is spoken at the latest. At the last mark they are over.
const LINE_MARKS: Array[float] = [2450.0, 3500.0, 4600.0, 6100.0, 6900.0, 7700.0, 8450.0]

## Put another node here before begin() to fly with other hazards.
var hazards: Node3D
var hazard_seed := randi()

var course := Course.new()
var distance := 0.0
var speed := CALM
var offset := Vector2.ZERO  # from the middle of the way, to the right and up

var _drift := Vector2.ZERO
var _slow := 0.0
var _pull := Vector2.ZERO
var _roll := 0.0  # seconds left
var _roll_side := 1.0
var _burst_wait := 0.0
var _active := false  # from begin() until everything is given back
var _flying := false  # until he arrives
var _focused := true
var _section: StringName = &""
var _talking := false
var _lines := 0
var _asked := false

var _player: Node3D
var _home: Transform3D
var _mode: Node.ProcessMode
var _view: Camera3D
var _camera := View.new()
var _guard: JumpGuard
var _body := Node3D.new()
var _lean := Node3D.new()
var _model := CharacterModel.new()
var _rings := Rings.new()
var _currents := WindCurrents.new()
var _clouds := CloudSea.new()
var _geese := Geese.new()
var _mountain := HerbMountain.new()
var _shore := FarShore.new()
var _puff := CloudBurstLook.new()
var _streaks := StreakLook.new()


func _ready() -> void:
	_body.name = "Body"
	_body.add_child(_lean)
	_model.setup(&"hanuman")
	# He turns around his waist, not around his feet.
	_model.position.y = -1.05
	_lean.add_child(_model)
	for node: Node in [_body, _camera, _rings, _currents, _clouds, _geese, _mountain, _shore, _puff]:
		add_child(node)
	_camera.add_child(_streaks)
	_rings.setup(course)
	_currents.setup(course)
	_geese.setup(course)
	_rings.passed.connect(_on_ring)
	hide()


func _exit_tree() -> void:
	_leave(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true


func begin(player: Node3D) -> void:
	if _active or is_queued_for_deletion():
		return
	_active = true
	_player = player
	_home = player.global_transform
	_mode = player.process_mode
	if player.has_method(&"set_control"):
		player.set_control(false)
	# His own body would fall. It comes along unseen, for the weather and for whoever looks for the player.
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_guard = JumpGuard.new()
	get_tree().root.add_child(_guard)
	if hazards == null and ResourceLoader.exists(HAZARDS):
		hazards = (load(HAZARDS) as GDScript).new()
	if hazards:
		add_child(hazards)
		hazards.setup(course, hazard_seed)
		hazards.struck.connect(_on_struck)
		hazards.boosted.connect(_gain)
		hazards.held.connect(_on_held)
		hazards.mainaka_touched.connect(_on_mainaka_touched)
	Dialogue.line_shown.connect(_on_line_shown)
	Dialogue.closed.connect(_on_dialogue_closed)
	Events.player_restored.connect(_on_player_restored)
	_view = get_viewport().get_camera_3d()
	_camera.place(course.frame_at(0.0))
	_camera.make_current()
	show()
	_flying = true
	_pose(0.0)
	_body.reset_physics_interpolation()
	_camera.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not _active:
		return
	if not is_instance_valid(_player):
		_leave(false)
	elif not _flying:
		_glide(delta)
	elif _focused:
		if Input.is_action_just_pressed(&"dodge"):
			roll()
		if Input.is_action_just_pressed(&"jump"):
			burst()
		step(delta, Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward"), Input.is_action_pressed(&"sprint"))
	else:
		step(delta, Vector2.ZERO, false)


## One tick. `steer` is -1 to 1 to the right and up. Tests call this by hand, faster than real time.
func step(delta: float, steer: Vector2, diving: bool) -> void:
	if not _flying:
		return
	var from := _body.global_position
	var old_distance := distance
	var old_offset := offset
	if _roll <= 0.0 and steer.x != 0.0:
		_roll_side = signf(steer.x)
	_roll = maxf(_roll - delta, 0.0)
	_burst_wait = maxf(_burst_wait - delta, 0.0)
	_steer(delta, steer, diving)
	_advance(delta, diving)
	_pose(delta)
	_rings.step(old_distance, distance, old_offset, offset)
	if hazards:
		hazards.step(delta, distance, from, _body.global_position)
	_tell()
	if _flying and distance >= course.length():
		_arrive()


func roll() -> void:
	if not _flying or _roll > 0.0:
		return
	_roll = ROLL_SECONDS
	_drift.x += _roll_side * ROLL_PUSH
	Events.sfx.emit(&"dodge", _body.global_position)
	if hazards:
		hazards.player_action(&"dodge")


func burst() -> void:
	if not _flying:
		return
	# The hazards hear every press, also while he has no breath for another burst.
	if hazards:
		hazards.player_action(&"jump")
	if _burst_wait > 0.0:
		return
	_burst_wait = BURST_WAIT
	_gain(BURST_GAIN)
	_puff.play(_body.global_transform)
	Events.sfx.emit(&"leap", _body.global_position)


# Solved exactly for the length of the tick, so that he flies the same at every rate.
func _steer(delta: float, steer: Vector2, diving: bool) -> void:
	var aim := steer.limit_length() * STEERING + _pull
	if diving:
		aim.y -= SINKING
	_pull = Vector2.ZERO
	var kept := exp(-AGILITY * delta)
	offset += aim * delta + (_drift - aim) * (1.0 - kept) / AGILITY
	_drift = aim + (_drift - aim) * kept
	for axis in 2:
		if absf(offset[axis]) > Course.ROOM[axis]:
			offset[axis] = signf(offset[axis]) * Course.ROOM[axis]
			_drift[axis] = 0.0


func _advance(delta: float, diving: bool) -> void:
	var aim := DIVING if diving else CALM
	if _currents.carries(distance, offset):
		aim += WIND_GAIN
	aim = clampf(aim * (1.0 - _slow), SLOWEST, FASTEST)
	_slow = 0.0
	var kept := exp(-PACE * delta)
	distance += aim * delta + (speed - aim) * (1.0 - kept) / PACE
	speed = aim + (speed - aim) * kept
	distance = minf(distance, course.length())


func _pose(delta: float) -> void:
	var frame := course.frame_at(distance)
	var carrying := _mountain.amount_at(distance, course.section_range(&"vision"))
	var hurry := (speed - SLOWEST) / (FASTEST - SLOWEST)
	var ease_in := 1.0 - exp(-6.0 * delta)
	var turned := Vector3(_drift.y * 0.016, _drift.x * -0.006, _drift.x * -0.021)
	if _roll > 0.0 and not Settings.get_value("reduced_motion"):
		turned.z -= _roll_side * TAU * smoothstep(0.0, 1.0, 1.0 - _roll / ROLL_SECONDS)
	_body.global_transform = Transform3D(frame.basis * Basis.from_euler(turned), frame * Vector3(offset.x, offset.y, 0.0))
	var lean := lerpf(-62.0, -80.0, hurry) if _flying else -12.0
	_lean.rotation.x = lerp_angle(_lean.rotation.x, deg_to_rad(lerpf(lean, -22.0, carrying)), ease_in if delta > 0.0 else 1.0)
	_model.set_motion(speed, false)
	_camera.follow(delta, frame, offset, hurry)
	_streaks.rush(distance, hurry)
	_clouds.follow(_body.global_position, course.section_at(distance) in [&"storm", &"vision"], delta)
	_geese.step(delta, distance, offset)
	_mountain.carry(carrying, _model.bone_position(&"hand_l") if _model.skeleton else _body.to_global(Vector3(-0.4, 1.5, 0.0)), frame.basis)
	_shore.visible = distance > 7600.0
	_player.global_position = _body.global_position


func _tell() -> void:
	var section := course.section_at(distance)
	if section != _section:
		_section = section
		# Not before the first tick: the quest has asked for the clouds by then.
		if MOODS.has(section):
			Events.mood_requested.emit(MOODS[section][0], MOODS[section][1])
	if distance < LINE_MARKS[0]:
		# The quest asks for the visions when its step begins, but they belong to the light.
		if Dialogue.active():
			Dialogue.clear()
		return
	if not _asked:
		_asked = true
		_talking = true
		Events.dialogue_requested.emit(VISIONS)
	var due := 0
	while due < LINE_MARKS.size() and distance >= LINE_MARKS[due]:
		due += 1
	while _talking and (_lines < due or due == LINE_MARKS.size()):
		Dialogue.advance()


func _on_line_shown(_speaker: String, _text: String, _line_mood: String) -> void:
	_lines += 1


func _on_dialogue_closed(id: StringName) -> void:
	if id == VISIONS and _asked:
		_talking = false
	elif not _flying:
		_leave(true)


func _arrive() -> void:
	_flying = false
	if hazards:
		hazards.clear()
	Events.story_event.emit(&"flight_done")
	finished.emit()
	# The last words are spoken in sight of the shore.
	if _active and not Dialogue.active():
		_leave(true)


func _glide(delta: float) -> void:
	var kept := exp(-0.5 * delta)
	distance += speed * (1.0 - kept) / 0.5
	speed *= kept
	offset *= exp(-0.6 * delta)
	_drift *= exp(-2.0 * delta)
	_pose(delta)


## Gives everything back. `home`: the player stands where the flight began, on firm ground.
func _leave(home: bool) -> void:
	if not _active:
		return
	_active = false
	_flying = false
	var player: Variant = _player
	_player = null
	Dialogue.line_shown.disconnect(_on_line_shown)
	Dialogue.closed.disconnect(_on_dialogue_closed)
	Events.player_restored.disconnect(_on_player_restored)
	_guard.queue_free()
	_guard = null
	hide()
	# Somebody else may have taken the view on purpose.
	if is_instance_valid(_view) and _view.is_inside_tree() and (_camera.current or not _camera.is_inside_tree()):
		_view.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(player):
		player.process_mode = _mode
		player.show()
		if home and player.is_inside_tree():
			if player.has_method(&"teleport"):
				player.teleport(_home.origin, _home.basis.get_euler().y)
			else:
				player.global_transform = _home
				player.reset_physics_interpolation()
		if player.has_method(&"set_control"):
			player.set_control(true)
	queue_free()


func _on_player_restored(_checkpoint: StringName) -> void:
	_leave(false)


func _gain(amount: float) -> void:
	speed = clampf(speed + amount, SLOWEST, FASTEST)


func _on_ring(at: Vector3) -> void:
	_gain(RING_GAIN)
	Events.sfx.emit(&"bell", at)


func _on_struck(slow: float, shake: float) -> void:
	speed = clampf(speed * (1.0 - slow), SLOWEST, FASTEST)
	_model.act(&"hit", 0.5)
	Events.camera_shake.emit(shake)


func _on_held(slow: float, pull: Vector2) -> void:
	_slow = maxf(_slow, slow)
	_pull += pull


func _on_mainaka_touched() -> void:
	_gain(TOUCH_GAIN)
	_model.act(&"pray", 1.2)
