class_name Animal
extends CharacterBody3D
## One animal of animals.json. It grazes and wanders around the place where it was put, flees from fast movement and fights, and comes back.
## Nothing can hurt it: it is no combatant and stands on no layer that strikes touch. The large ones stand on the world's layer, so they
## block the way.
## Animations besides those of every character: `graze`, `lie`, `fly`. Without them it stands.

enum State { REST, WALK, FLEE, LAND, WAIT, RISE, LEAVE }

const DATA := "res://data/animals.json"
const STOP := 120.0
const GONE := 220.0
const FAST := 4.5  # someone who moves faster than this is running
const FIGHT := 28.0
const CALM_AFTER := 4.0
const RISING := 1.4
const GRAVITY := 22.0
const STRIDE := 3.0  # the ground is looked at every so many metres of a way
const STEEP := 0.8  # rise for each metre
const SWIMS := 50.0  # `depth` from which it stays on top of the water
const CELL := 4.0

@export var kind: StringName = &"deer"
## For the one that lies across a trail, its -Z pointing off the trail. When this id is used it gets up, walks off that way and lives there.
@export var interact_id: StringName

var home := Vector3.ZERO
var model := CharacterModel.new()

var _data: Dictionary
var _state := State.REST
var _target := Vector3.ZERO
var _from := Vector3.ZERO
var _left := 0.0
var _scared := 0.0
var _watch := randf() * 0.25
var _pace := 0.0
var _stuck := 0.0
var _range := 0.0
var _placed := false
var _air := false
var _hovers := false
var _time := randf() * 10.0
var _pose: StringName
var _head: HeadTurn
var _timer := Timer.new()

static var _all: Dictionary
static var _levels: Dictionary[Vector2i, float] = {}
static var _levels_of := 0


## Turns the head on top of whatever the animation does.
class HeadTurn extends SkeletonModifier3D:
	var goal := 0.0
	var bone := -1
	var _yaw := 0.0

	func _process_modification_with_delta(delta: float) -> void:
		_yaw = lerpf(_yaw, goal, 1.0 - exp(-4.0 * delta))
		var skeleton := get_skeleton()
		if absf(_yaw) < 0.005 or not skeleton:
			return
		var up := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(up, _yaw) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


static func kinds() -> Dictionary:
	if _all.is_empty():
		_all = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return _all


## How far a point is from whoever looks at the world.
static func distance_to_view(node: Node, at: Vector3) -> float:
	var eye: Node3D = node.get_viewport().get_camera_3d()
	if not eye:
		eye = node.get_tree().get_first_node_in_group(&"player") as Node3D
	return eye.global_position.distance_to(at) if eye else 0.0


func _ready() -> void:
	if not kinds().has(kind):
		push_warning("There is no animal '%s'" % kind)
		set_physics_process(false)
		model.free()
		_timer.free()
		queue_free()
		return
	_data = kinds()[kind]
	_range = _data.range
	_hovers = _data.get("hovers", false)
	_air = _hovers
	collision_layer = 1 if _data.get("solid", false) else 0
	collision_mask = 0b1111 if _data.get("solid", false) else 1
	_shapes()
	add_child(model)
	model.setup(kind)
	if not ResourceLoader.exists("res://models/characters/%s.glb" % kind):
		model.scale = Vector3.ONE * _data.height / 2.0
	model.walk_speed = _data.walk
	model.run_speed = _data.run
	model.sprint_speed = _data.run * 2.0
	if model.player:
		for pose: StringName in [&"graze", &"lie", &"fly"]:
			if model.player.has_animation(pose):
				model.player.get_animation(pose).loop_mode = Animation.LOOP_LINEAR
	if model.skeleton and model.skeleton.find_bone("head") >= 0:
		_head = HeadTurn.new()
		_head.bone = model.skeleton.find_bone("head")
		model.skeleton.add_child(_head)
	_timer.timeout.connect(_check_distance)
	add_child(_timer)
	Events.combat_outcome.connect(func(outcome: Dictionary) -> void: _on_fight(outcome.position))
	Events.interacted.connect(_on_interacted)
	if interact_id != &"":
		_state = State.WAIT
		_hold(&"lie")
	else:
		_rest()


func _physics_process(delta: float) -> void:
	if not _placed:
		_place()
		return
	_time += delta
	_left -= delta
	_scared -= delta
	_watch -= delta
	if _watch <= 0.0:
		_watch = 0.25
		_look_out()
	match _state:
		State.REST:
			if _left <= 0.0:
				_wander()
		State.RISE:
			if _left <= 0.0:
				_leave(0.0)
		State.WALK, State.FLEE, State.LAND, State.LEAVE:
			if _arrived():
				_on_arrived()
			elif _stuck > 1.0 or (_state == State.WALK and _left <= 0.0):
				_on_blocked()
	if _air:
		_fly(delta)
	else:
		_walk(delta)


## Only here is the world around it sure to be there.
func _place() -> void:
	_placed = true
	var ground := _surface(global_position.x, global_position.z, global_position.y, 4.0, 60.0)
	if ground != INF:
		global_position.y = ground + (_data.fly if _hovers else 0.0)
	home = global_position - Vector3.UP * (_data.fly if _hovers else 0.0)
	_target = global_position
	reset_physics_interpolation()
	_timer.start(randf_range(0.8, 1.2))
	_check_distance()


## Far away it stops. Only this one look in a second is left.
func _check_distance() -> void:
	var away := distance_to_view(self, global_position)
	model.visible = away < GONE
	var awake := away < STOP
	if awake == is_physics_processing():
		return
	set_physics_process(awake)
	if awake:
		model.process_mode = Node.PROCESS_MODE_INHERIT
		return
	if _air and not _hovers:
		var ground := _surface(home.x, home.z, home.y, 4.0, 60.0)
		global_position = Vector3(home.x, ground if ground != INF else home.y, home.z)
		_air = false
		reset_physics_interpolation()
	velocity = Vector3.ZERO
	_pace = 0.0
	if _state in [State.WALK, State.FLEE, State.LAND]:
		_rest()
	model.set_motion(0.0, true)
	if model.player:
		model.player.advance(0.3)  # out of the stride before it freezes
	model.process_mode = Node.PROCESS_MODE_DISABLED


# What it notices

func _look_out() -> void:
	var here := global_position
	var gaze := 25.0 if _state == State.WAIT else 14.0
	var seen := INF
	if _head:
		_head.goal = 0.0
	for group: StringName in [&"player", &"combatant"]:
		for node in get_tree().get_nodes_in_group(group):
			var other := node as Node3D
			if not other or not other.is_visible_in_tree():
				continue
			var gap := here.distance_to(other.global_position)
			if gap < gaze and gap < seen and _head:
				var side := global_basis.inverse() * (other.global_position - here)
				var yaw := atan2(-side.x, -side.z)
				if absf(yaw) < 1.9:
					seen = gap
					_head.goal = clampf(yaw, -1.1, 1.1)
			var running := other is CharacterBody3D and (other as CharacterBody3D).velocity.length() > FAST
			if gap < _data.shy or (running and gap < _data.alarm):
				_flee(other.global_position)


func _on_fight(at: Vector3) -> void:
	if is_physics_processing() and _placed and global_position.distance_to(at) < FIGHT:
		_flee(at)


func _on_interacted(id: StringName) -> void:
	if id == interact_id and _state == State.WAIT:
		interact_id = &""
		_state = State.RISE
		_left = RISING
		_hold(&"")


# What it does

func _rest() -> void:
	_state = State.REST
	_left = randf_range(0.2, 1.5) if _hovers else randf_range(4.0, 11.0)
	_target = global_position
	_hold(StringName(_data.calm.pick_random()))


func _wander() -> void:
	var out := Vector2.from_angle(randf() * TAU) * _range * sqrt(randf())
	var spot := home + Vector3(out.x, 0.0, out.y)
	if _hovers:
		var ground := _surface(spot.x, spot.z, global_position.y, 4.0, 12.0)
		if ground != INF:
			spot.y = ground + randf_range(0.4, _data.fly)
			_set_out(State.WALK, spot)
		else:
			_rest()
		return
	spot = _reach(spot)
	if _flat(spot - global_position).length() > 1.5:
		_set_out(State.WALK, spot)
	else:
		_left = 1.0


func _flee(from: Vector3) -> void:
	if _state in [State.WAIT, State.RISE, State.LEAVE]:
		return
	_from = from
	_scared = CALM_AFTER
	if _state != State.FLEE:
		_escape(0.0)


## `turned`: how far from straight away it looks for a way first.
func _escape(turned: float) -> void:
	var away := _flat(global_position - _from).normalized()
	if away == Vector3.ZERO:
		away = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	away = away.rotated(Vector3.UP, turned + randf_range(-0.25, 0.25))
	if _data.has("fly"):
		var spot := global_position + away * (5.0 if _hovers else 26.0)
		var ground := _surface(spot.x, spot.z, global_position.y, 60.0, 60.0)
		spot.y = (ground if ground != INF else home.y) + _data.fly * randf_range(0.8, 1.2)
		_air = true
		_set_out(State.FLEE, spot)
		return
	var best := global_position
	for angle: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
		var spot := _reach(global_position + away.rotated(Vector3.UP, angle) * 20.0)
		if spot.distance_squared_to(global_position) > best.distance_squared_to(global_position):
			best = spot
		if best.distance_to(global_position) > 12.0:
			break
	if best.distance_to(global_position) > 1.5:
		_set_out(State.FLEE, best)
	else:
		_rest()
		_left = 1.0


func _leave(turned: float) -> void:
	var ahead := _flat(-global_basis.z).normalized().rotated(Vector3.UP, turned)
	var best := global_position
	for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, PI]:
		var spot := _reach(global_position + ahead.rotated(Vector3.UP, angle) * 14.0)
		if spot.distance_squared_to(global_position) > best.distance_squared_to(global_position):
			best = spot
		if best.distance_to(global_position) > 10.0:
			break
	home = best
	_range = minf(_range, 6.0)
	_set_out(State.LEAVE, best)


func _set_out(state: State, target: Vector3) -> void:
	_state = state
	_target = target
	_stuck = 0.0
	_left = global_position.distance_to(target) / _data.walk * 2.0 + 4.0
	_hold(&"fly" if _air else &"")


func _arrived() -> bool:
	if _air:
		return global_position.distance_to(_target) < (2.0 if _state == State.FLEE else 0.25)
	return _flat(_target - global_position).length() < maxf(0.4, _data.length * 0.4)


func _on_arrived() -> void:
	if _state == State.FLEE:
		if _scared > 0.0:
			_escape(0.0)
			return
		if _air and not _hovers:
			_land()
			return
	if _state == State.LAND:
		global_position = _target
		velocity = Vector3.ZERO
		_air = false
	_rest()


func _on_blocked() -> void:
	var turned := randf_range(1.0, 2.2) * (1.0 if randf() < 0.5 else -1.0)
	if _state == State.FLEE:
		_escape(turned)
	elif _state == State.LEAVE:
		_leave(turned)
	else:
		_rest()


## Back to its home, or down where it is while somebody still walks about there.
func _land() -> void:
	for tried in 6:
		var out := Vector2.from_angle(randf() * TAU) * _range * sqrt(randf())
		var middle := home if tried < 4 and home.distance_to(_from) > _data.alarm else global_position
		var ground := _surface(middle.x + out.x, middle.z + out.y, home.y, 30.0, 60.0)
		if ground != INF:
			_set_out(State.LAND, Vector3(middle.x + out.x, ground, middle.z + out.y))
			return
	_set_out(State.LAND, home)


# How it moves

func _walk(delta: float) -> void:
	var goes := _state in [State.WALK, State.FLEE, State.LEAVE]
	if not goes and _pace == 0.0 and (is_on_floor() or _data.depth > SWIMS) and velocity.length_squared() < 0.01:
		model.set_motion(0.0, true)
		return
	var wanted: float = 0.0 if not goes else _data.run if _state == State.FLEE else _data.walk
	if goes:
		# It walks where it looks, so its feet never slide sideways.
		var way := _flat(_target - global_position)
		var turn := angle_difference(rotation.y, atan2(-way.x, -way.z))
		var most := (5.0 if _state == State.FLEE else 2.2) * delta
		rotation.y += clampf(turn, -most, most)
		wanted *= maxf(0.12, cos(clampf(turn, -PI * 0.5, PI * 0.5)))
	_pace = move_toward(_pace, wanted, _data.run * 1.5 * delta)
	var ahead := -global_basis.z * _pace
	velocity = Vector3(ahead.x, velocity.y - GRAVITY * delta, ahead.z)
	move_and_slide()
	if _data.depth > SWIMS:
		var level := _level(global_position.x, global_position.z)
		if global_position.y < level:
			global_position.y = level
			velocity.y = 0.0
	var real := _flat(get_real_velocity()).length()
	_stuck = _stuck + delta if goes and real < _pace * 0.3 else 0.0
	_tilt(delta)
	model.set_motion(minf(real, _pace), true)


func _fly(delta: float) -> void:
	var way := _target - global_position
	var speed: float = _data.walk if _state == State.WALK else _data.run
	velocity = velocity.lerp(way.limit_length(minf(speed, way.length() * 1.5 + 0.2)), 1.0 - exp(-2.5 * delta))
	var step := velocity
	if _hovers:
		step += Vector3(sin(_time * 5.3) * 0.4, sin(_time * 11.0) * 0.5, cos(_time * 4.1) * 0.4)
	global_position += step * delta
	if _flat(velocity).length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), 1.0 - exp(-5.0 * delta))
	model.basis = model.basis.orthonormalized().slerp(Basis.IDENTITY, 1.0 - exp(-6.0 * delta)).scaled(model.scale)
	model.set_motion(velocity.length(), false)


## Four feet follow the slope.
func _tilt(delta: float) -> void:
	var up := Vector3.UP
	if is_on_floor():
		up = (global_basis.inverse() * get_floor_normal()).normalized()
	var size := model.scale
	model.basis = model.basis.orthonormalized().slerp(Basis(Quaternion(Vector3.UP, up)), 1.0 - exp(-6.0 * delta)).scaled(size)


func _hold(pose: StringName) -> void:
	if _pose != &"":
		model.release(_pose)
	_pose = pose if model.player and model.player.has_animation(pose) and pose != &"idle" else &""
	if _pose != &"":
		model.hold(_pose)


# The ground

## As far as it can walk towards a point: not into deep water, up a wall or down a cliff.
func _reach(to: Vector3) -> Vector3:
	var good := global_position
	var way := _flat(to - good)
	var steps := ceili(way.length() / STRIDE)
	for n in steps:
		var at := global_position + way * float(n + 1) / steps
		at.y = _surface(at.x, at.z, good.y, STRIDE, STRIDE)
		if at.y == INF or absf(at.y - good.y) > way.length() / steps * STEEP:
			break
		good = at
	return good


## Where it would stand, or INF where it can't.
func _surface(x: float, z: float, near: float, above: float, below: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, near + above, z), Vector3(x, near - below, z), 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var level := _level(x, z)
	if _data.depth > SWIMS and level > -INF and (hit.is_empty() or hit.position.y < level):
		return level
	if hit.is_empty() or hit.collider is CharacterBody3D or level - hit.position.y > _data.depth:
		return INF
	return hit.position.y


## The height of the water, or -INF. The world's own answer is slow, so it is asked once for each small square.
func _level(x: float, z: float) -> float:
	var world := get_tree().get_first_node_in_group(&"world")
	var terrain: WorldTerrain = world.get(&"terrain") as WorldTerrain if world else null
	if not terrain:
		return -INF
	if _levels_of != terrain.get_instance_id():
		_levels_of = terrain.get_instance_id()
		_levels.clear()
	var cell := Vector2i(floori(x / CELL), floori(z / CELL))
	if not _levels.has(cell):
		_levels[cell] = WorldWater.level_at(terrain, Vector3((cell.x + 0.5) * CELL, 0.0, (cell.y + 0.5) * CELL))
	return _levels[cell]


func _shapes() -> void:
	var feet := CapsuleShape3D.new()
	feet.radius = clampf(_data.length * 0.2, 0.05, 0.5)
	feet.height = maxf(_data.height * 0.8, feet.radius * 2.0)
	$Feet.shape = feet
	$Feet.position.y = feet.height * 0.5
	$Feet.disabled = _hovers
	if not _data.get("solid", false):
		$Body.free()
		return
	# Off the ground, so that a slope does not lift it.
	var body := CapsuleShape3D.new()
	body.radius = _data.height * 0.28
	body.height = _data.length
	$Body.shape = body
	$Body.position.y = _data.height * 0.65


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
