class_name Ally
extends CharacterBody3D
## One of the vanara army: follows the player, holds a post, fights beside the player and never decides the fight.
## Set `kind` (from data/allies.json) before adding it.

enum State { FOLLOW, HOLD, FIGHT, FALL_BACK, KNEEL, LEAVE }

const Language := preload("res://actors/allies/body_language.gd")
const DATA := "res://data/allies.json"
const WORLD := 0b1
const SOLID := 0b1000001  # world and climb
const GRAVITY := 24.0
const ACCELERATION := 24.0
const WALK := 1.4
## Places in the group: metres to the side of the player and behind. The middle stays free for the camera.
const SLOTS: Array[Vector2] = [
	Vector2(1.9, 2.8), Vector2(-2.0, 3.1), Vector2(3.5, 3.4), Vector2(-3.7, 3.1), Vector2(2.4, 5.0),
	Vector2(-2.2, 5.3), Vector2(4.4, 4.9), Vector2(-4.6, 4.7), Vector2(5.6, 3.0), Vector2(-5.7, 2.7),
]
const LEAP_BEYOND := 25.0
const LEAP_MOST := 40.0
const WARP_BEYOND := 60.0
const PLAYER_ROOM := 0.9
const SIGHT := 16.0
## How far from the player, or from the post, an enemy may be to be taken on, and to be kept.
const TAKE := 18.0
const KEEP := 23.0
const FIGHTERS_EACH := 2
const HURT := 0.3
const FIT := 0.6
const KNEEL_SECONDS := 8.0
const DROP := 3.0

@export var kind: StringName = &"vanara_a"

var state := State.FOLLOW
## The enemy this one fights, or null.
var target: Node3D
var slot := 0
var model: CharacterModel
var executor: StrikeExecutor
var language: Language

var _combatant := Combatant.new()
var _attacks: Array[AttackDef] = []
var _attack: AttackDef
var _speed := 10.0
var _turn := 10.0
var _radius := 0.4
var _rest := [1.5, 2.5]

var _player: Node3D
var _player_at := Vector3.ZERO
var _player_velocity := Vector3.ZERO
var _rope := Vector3.ZERO    # trails behind the player, so that the group follows the way and not the camera
var _heading := Vector3.FORWARD
var _posted := false
var _post := Vector3.ZERO
var _post_yaw := 0.0
var _leaving := false
var _locked: Node3D

var _hurt := false
var _calm := 0.0             # seconds since the last wound
var _last_health := 0.0
var _kneel_left := 0.0
var _pause := 0.0            # seconds until the next strike
var _look_left := 0.0        # seconds until the next look around for an enemy
var _moving := false
var _leaping := false
var _air := 0.0
var _leap_wait := 0.0
var _stuck := 0.0
var _hops := 0
var _patience := 0.0         # seconds to stand still after every way has failed
var _push := Vector3.ZERO
var _before := Vector3.ZERO


func _ready() -> void:
	add_to_group(&"combatant")
	add_to_group(&"allies")
	collision_layer = 0b1000
	collision_mask = SOLID
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.5
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA)).kinds
	if not data.has(String(kind)):
		push_error("There is no ally '%s' in %s" % [kind, DATA])
		kind = &"vanara_a"
	_build(data[String(kind)])
	slot = _free_slot()
	_rope = global_position
	_before = global_position
	Events.lock_changed.connect(func(locked: Node3D) -> void: _locked = locked)


func get_combatant() -> Combatant:
	return _combatant


## Stays at a place in the world, looks along `yaw` and fights whoever comes near.
func hold(at: Vector3, yaw := 0.0) -> void:
	_posted = true
	_post = at
	_post_yaw = yaw


func follow() -> void:
	_posted = false


## The fight is over for this one: cheers, leaps away from the player and is gone.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	target = null
	executor.cancel()
	if state == State.KNEEL:
		_stand_up()
	state = State.LEAVE
	model.act(&"cheer", 1.8)
	_leap_wait = 1.8 + randf() * 0.6
	get_tree().create_timer(9.0, false, true).timeout.connect(queue_free)


func _build(row: Dictionary) -> void:
	_speed = row.speed
	_turn = row.turn
	_radius = row.radius
	_rest = row.pause
	for entry: Dictionary in row.attacks:
		var def := AttackDef.new()
		for key: String in entry:
			def.set(key, entry[key])
		_attacks.append(def)
	_attack = _attacks.pick_random()
	var capsule := CapsuleShape3D.new()
	capsule.radius = _radius
	capsule.height = row.height
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)
	_combatant.team = &"vanara"
	_combatant.max_health = row.health
	_combatant.max_poise = row.poise
	add_child(_combatant)
	_last_health = _combatant.health
	model = CharacterModel.new()
	model.setup(StringName(row.model))
	model.scale = Vector3.ONE * float(row.scale)
	model.walk_speed *= row.scale
	model.run_speed *= row.scale
	model.sprint_speed *= row.scale
	add_child(model)
	executor = StrikeExecutor.new()
	add_child(executor)
	executor.setup(self, _combatant, model)
	language = Language.new()
	language.setup(kind, model)
	language.turns = false
	model.add_child(language)
	executor.phase_changed.connect(_on_phase)
	_combatant.health_changed.connect(_on_health)
	_combatant.pushed.connect(func(velocity_given: Vector3) -> void: _push = velocity_given)
	_combatant.staggered.connect(func(seconds: float) -> void: model.act(&"hit", seconds))
	_combatant.defeated.connect(_kneel)


func _free_slot() -> int:
	var taken := {}
	for other in get_tree().get_nodes_in_group(&"allies"):
		if other != self:
			taken[other.slot] = true
	var free := 0
	while taken.has(free):
		free += 1
	return free


func _physics_process(delta: float) -> void:
	_watch_player(delta)
	_calm += delta
	_pause -= delta
	_leap_wait -= delta
	_patience -= delta
	if _leaping:
		_fly(delta)
	else:
		_decide(delta)
		_walk(delta)
	executor.tick()


# --- what to do --------------------------------------------------------------------------------

func _watch_player(delta: float) -> void:
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		_player_velocity = Vector3.ZERO
		if not _player:
			return
		_player_at = _player.global_position
		_rope = global_position
		# Nobody can be pushed or blocked by a friend, also in the moment before that one has stepped aside.
		if _player is PhysicsBody3D:
			add_collision_exception_with(_player)
	var moved := _player.global_position - _player_at
	_player_at = _player.global_position
	_player_velocity = moved / delta if moved.length() < 2.0 else Vector3.ZERO
	var behind := _flat(_rope - _player_at)
	if behind.length() > 1.5:
		behind = behind.limit_length(1.5)
		_heading = -behind.normalized()
	_rope = _player_at + behind


func _decide(delta: float) -> void:
	if not is_instance_valid(target):
		target = null
	if state == State.KNEEL:
		_kneel_left -= delta
		if _kneel_left <= 0.0:
			_stand_up()
		return
	if _leaving:
		return
	if _calm > 3.0:
		_combatant.heal(_combatant.max_health * 0.06 * delta)
	if _combatant.health < _combatant.max_health * HURT:
		_hurt = true
	elif _combatant.health > _combatant.max_health * FIT:
		_hurt = false
	# A strike that has begun is finished, whoever is locked meanwhile.
	if not executor.busy():
		if target and (_hurt or not _worth(target, KEEP)):
			target = null
		_look_left -= delta
		if not target and not _hurt and _look_left <= 0.0:
			_look_left = 0.25
			_choose()
	if target:
		state = State.FIGHT
	elif _hurt:
		state = State.FALL_BACK
	else:
		state = State.HOLD if _posted else State.FOLLOW


func _choose() -> void:
	var best := INF
	for node in get_tree().get_nodes_in_group(&"combatant"):
		var enemy := node as Node3D
		if not enemy or not _worth(enemy, TAKE) or enemy.global_position.distance_to(global_position) > SIGHT:
			continue
		var fighters := 0
		for other in get_tree().get_nodes_in_group(&"allies"):
			if other.target == enemy:
				fighters += 1
		if fighters >= FIGHTERS_EACH:
			continue
		# Rather an enemy that nobody fights yet.
		var cost := enemy.global_position.distance_to(global_position) + fighters * 5.0
		if cost < best:
			best = cost
			target = enemy
	if target:
		_stuck = 0.0
		_hops = 0
		_pause = randf_range(0.1, 0.6)


## The duel with Vali (team `duel`) belongs to the player alone.
func _worth(enemy: Variant, reach: float) -> bool:
	if not is_instance_valid(enemy) or enemy == _locked or not enemy.is_inside_tree() or enemy.is_queued_for_deletion():
		return false
	if not enemy.has_method(&"get_combatant"):
		return false
	var other: Combatant = enemy.get_combatant()
	if not other or other.team != &"rakshasa" or other.is_defeated():
		return false
	return enemy.global_position.distance_to(_middle()) < reach


func _middle() -> Vector3:
	return _post if _posted or not _player else _player_at


func _on_phase(phase: StringName) -> void:
	if phase == &"active":
		Events.sfx.emit(&"swing_heavy" if _attack.heavy else &"swing_light", global_position + Vector3.UP * 1.2)
	elif phase == &"idle":
		_attack = _attacks.pick_random()
		_pause = randf_range(_rest[0], _rest[1])


func _on_health(now: float, _most: float) -> void:
	if now < _last_health:
		_calm = 0.0
	_last_health = now


func _kneel() -> void:
	target = null
	if _leaving:
		return
	state = State.KNEEL
	_kneel_left = KNEEL_SECONDS
	model.hold(&"down")


func _stand_up() -> void:
	model.release(&"down")
	_combatant.revive()
	_hurt = false
	state = State.HOLD if _posted else State.FOLLOW


# --- how to move -------------------------------------------------------------------------------

func _walk(delta: float) -> void:
	var wish := Vector3.ZERO
	if _combatant.can_act():
		wish = _wish(delta)
	if _leaping:
		return
	var flat := _flat(velocity).move_toward(wish, ACCELERATION * delta)
	velocity = Vector3(flat.x, velocity.y - GRAVITY * delta, flat.z)
	if is_on_floor():
		velocity.y = maxf(velocity.y, -2.0)
	var own := velocity
	velocity += _push
	_push = _push.move_toward(Vector3.ZERO, ACCELERATION * delta)
	move_and_slide()
	velocity = Vector3(own.x, velocity.y, own.z)
	var moved := _flat(global_position - _before) / delta
	_before = global_position
	language.still = state != State.KNEEL and wish == Vector3.ZERO and not target and moved.length() < 0.3
	model.set_motion(moved.length(), is_on_floor() or velocity.y > -4.0)
	_notice_stuck(wish, moved, delta)


## The wanted velocity over the ground. It may also start a strike or a leap.
func _wish(delta: float) -> Vector3:
	if executor.busy():
		if executor.phase() == &"windup" and is_instance_valid(target):
			_face(target.global_position - global_position, delta)
		if executor.phase() != &"active":
			return Vector3.ZERO
		return _safe(-global_basis.z * _attack.lunge * Engine.physics_ticks_per_second / _attack.active)
	if _leaving:
		return _go_away()
	var aside := _step_aside()
	if aside != Vector3.ZERO:
		_face(aside, delta)
		return _safe(aside)
	if target:
		return _close_in(delta)
	return _go_home(delta)


func _close_in(delta: float) -> Vector3:
	var way := target.global_position - global_position
	var gap := _flat(way).length()
	_face(way, delta)
	var reach := _attack.reach + 0.7
	if gap > reach:
		return _travel(way, minf(_speed, 1.5 + (gap - reach) * 4.0))
	var ahead := (-global_basis.z).dot(_flat(way).normalized()) > 0.92
	if _pause <= 0.0 and ahead and absf(way.y) < 1.5:
		executor.start(_attack)
		return Vector3.ZERO
	var apart := _apart(1.4)
	if gap < _radius + 0.5:
		apart -= _flat(way).normalized()
	return _safe(apart.normalized() * WALK) if apart.length() > 0.1 else Vector3.ZERO


## To the slot behind the player, to the post, or out of the fight.
func _go_home(delta: float) -> Vector3:
	var follows := not _posted and _player
	if not _posted and not _player:
		return Vector3.ZERO
	var far := (_middle() - global_position).length()
	if follows and (far > WARP_BEYOND or _hops > 3 and far > 12.0) and _hit(_player_at + Vector3.UP, _player_at + Vector3.DOWN * 2.0) != Vector3.INF:
		_warp()
		return Vector3.ZERO
	if _patience > 0.0:
		return Vector3.ZERO
	var goal := _post if _posted else _slot_point()
	if state == State.FALL_BACK:
		goal = _shelter(goal)
	if far > LEAP_BEYOND and _leap_wait <= 0.0:
		_leap_wait = 1.0
		if _leap(goal):
			return Vector3.ZERO
	var way := _flat(goal - global_position)
	var gap := way.length()
	var beside := _player_velocity if follows else Vector3.ZERO
	beside.y = 0.0
	if beside.length() > 0.5 or gap > 1.5:
		_moving = true
	elif gap < 0.4:
		_moving = false
	if not _moving:
		_idle(delta)
		return Vector3.ZERO
	var wish := beside + way * 1.8
	if wish.length() < WALK:
		if beside != Vector3.ZERO:
			return Vector3.ZERO
		wish = way.normalized() * WALK
	# Behind after a sprint: hurries.
	wish = _travel(wish, minf(wish.length(), _speed * remap(clampf(far, 8.0, 20.0), 8.0, 20.0, 1.0, 1.4)))
	_face(wish, delta)
	return wish * maxf(0.3, (-global_basis.z).dot(wish.normalized()))


func _idle(delta: float) -> void:
	if language.still and language.focus != Vector3.INF:
		_face(language.focus - global_position, delta * 0.4)
	elif _posted:
		_face(-Basis(Vector3.UP, _post_yaw).z, delta * 0.4)


func _slot_point() -> Vector3:
	var place := SLOTS[slot % SLOTS.size()]
	var side := _heading.cross(Vector3.UP)
	for share: float in [1.0, 0.7]:
		var ground := _ground(_player_at + (side * place.x - _heading * place.y) * share)
		if ground != Vector3.INF and absf(ground.y - _player_at.y) < 5.0:
			return ground
	return _player_at - _heading * PLAYER_ROOM * 3.5


## Behind the player, seen from the nearest enemy.
func _shelter(goal: Vector3) -> Vector3:
	var nearest: Node3D
	for node in get_tree().get_nodes_in_group(&"combatant"):
		if _worth_fearing(node) and (not nearest
				or node.global_position.distance_to(global_position) < nearest.global_position.distance_to(global_position)):
			nearest = node
	if not nearest:
		return goal
	var away := _flat(_middle() - nearest.global_position).normalized()
	var spread := away.cross(Vector3.UP) * (1.6 if slot % 2 else -1.6)
	var ground := _ground(_middle() + away * 6.0 + spread)
	return goal if ground == Vector3.INF else ground


func _worth_fearing(node: Node) -> bool:
	if not node is Node3D or not node.has_method(&"get_combatant") or node.global_position.distance_to(_middle()) > KEEP:
		return false
	var other: Combatant = node.get_combatant()
	return other and other.team == &"rakshasa" and not other.is_defeated()


## Out of the way of the player, before the two would touch.
func _step_aside() -> Vector3:
	if not _player or absf(_player_at.y - global_position.y) > 2.0:
		return Vector3.ZERO
	var from_player := _flat(global_position - _player_at)
	var coming := _flat(_player_velocity)
	var soon := clampf(coming.dot(from_player) / maxf(coming.length_squared(), 0.01), 0.0, 0.4)
	if (from_player - coming * soon).length() > PLAYER_ROOM + maxf(_radius - 0.4, 0.0):
		return Vector3.ZERO
	var side := from_player.normalized()
	if coming.length() > 0.5:
		side = coming.cross(Vector3.UP).normalized()
		if side.dot(from_player) < 0.0:
			side = -side
	if side == Vector3.ZERO:
		side = global_basis.x
	if test_move(global_transform.translated(Vector3.UP * 0.3), side * 0.6):
		side = -side
	return side * maxf(3.5, coming.length() * 0.7)


## Bends a way around the player, away from the other allies and back from a drop.
func _travel(way: Vector3, speed: float) -> Vector3:
	var course := _flat(way).normalized()
	if _player:
		var to_player := _flat(_player_at - global_position)
		if to_player.length() < 2.4 and course.dot(to_player.normalized()) > 0.4:
			var side := to_player.cross(Vector3.UP).normalized()
			course = (course + side * (1.5 if side.dot(course) >= 0.0 else -1.5)).normalized()
	return _safe((course + _apart(1.5)).normalized() * speed)


func _apart(room: float) -> Vector3:
	var sum := Vector3.ZERO
	for other: Node3D in get_tree().get_nodes_in_group(&"allies"):
		var apart := _flat(global_position - other.global_position)
		if other == self or apart.length() >= room:
			continue
		if apart.length() < 0.01:  # both in the same spot
			apart = Vector3.RIGHT.rotated(Vector3.UP, slot) * 0.01
		sum += apart.normalized() * (room - apart.length())
	return sum


## The same velocity, turned until there is ground ahead, or none.
func _safe(wish: Vector3) -> Vector3:
	if not is_on_floor() or wish == Vector3.ZERO:
		return wish
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var tried := wish.rotated(Vector3.UP, turn)
		var ahead := 0.5 + wish.length() * 0.2
		var from := global_position + tried.normalized() * ahead
		if _hit(from + Vector3.UP * (0.5 + ahead * 1.3), from + Vector3.DOWN * (DROP + 0.2), SOLID) != Vector3.INF:
			return tried
	return Vector3.ZERO


func _notice_stuck(wish: Vector3, moved: Vector3, delta: float) -> void:
	var goes := state in [State.FOLLOW, State.HOLD, State.FALL_BACK, State.FIGHT]
	if not goes or _patience > 0.0 or executor.busy() or not _combatant.can_act() or not _moving and not target:
		_stuck = 0.0
		return
	# Standing at the edge of a drop is no wish, but the goal is still far.
	var held := wish == Vector3.ZERO and not target and _flat(_middle() - global_position).length() > 9.0
	if held or wish.length() > 1.0 and moved.dot(wish.normalized()) < wish.length() * 0.25:
		_stuck += delta
	else:
		_stuck = maxf(_stuck - delta * 0.5, 0.0)
		if _stuck == 0.0:
			_hops = 0
	if _stuck < 0.5 or not is_on_floor():
		return
	_stuck = 0.2
	_hops += 1
	if target and _hops > 3:
		target = null
		_look_left = 2.0
	elif _hops > 4:
		_patience = 3.0
		_hops = 2
	elif _hops > 2 and not target and _leap(_post if _posted else _slot_point()):
		pass
	else:
		var way := _flat((target.global_position if target else _middle()) - global_position).normalized()
		_take_off(way * 4.0 + Vector3.UP * (6.5 if _hops == 1 else 9.0))


# --- leaping -----------------------------------------------------------------------------------

## A free arc to that place, or as far towards it as one leap goes.
func _leap(to: Vector3) -> bool:
	if not is_on_floor():
		return false
	if not _posted and not _leaving:
		to += _flat(_player_velocity).limit_length(8.0) * 0.8
	if (to - global_position).length() > LEAP_MOST:
		to = global_position + (to - global_position).limit_length(LEAP_MOST)
	to = _ground(to)
	if to == Vector3.INF:
		return false
	var way := to - global_position
	var least := clampf(_flat(way).length() / 24.0, 0.7, 1.8)
	for share: float in [1.0, 1.35, 1.8]:
		var seconds := least * share
		var start := way / seconds + Vector3.UP * GRAVITY * seconds * 0.5
		if _free_arc(start, seconds):
			_take_off(start)
			return true
	return false


func _free_arc(start: Vector3, seconds: float) -> bool:
	var last := global_position + Vector3.UP
	for i in range(1, 11):
		var time := seconds * i / 10.0
		var next := global_position + start * time + Vector3.DOWN * GRAVITY * time * time * 0.5 + Vector3.UP
		if _hit(last, next, SOLID) != Vector3.INF:
			return false
		last = next
	return true


func _take_off(start: Vector3) -> void:
	velocity = start
	_leaping = true
	_air = 0.0
	language.still = false
	rotation.y = _yaw(start) if _flat(start).length() > 0.5 else rotation.y
	model.act(&"jump", 0.5)
	Events.sfx.emit(&"leap", global_position)


func _fly(delta: float) -> void:
	_air += delta
	velocity.y -= GRAVITY * delta
	var wanted := _flat(velocity)
	move_and_slide()
	velocity = Vector3(wanted.x, velocity.y, wanted.z)
	model.set_motion(wanted.length(), false)
	if is_on_floor() and _air > 0.1 or _air > 6.0:
		_leaping = false
		_before = global_position
		velocity = wanted.limit_length(4.0)
		if _combatant.can_act():
			model.act(&"land", 0.3)
		Events.sfx.emit(&"land_soft", global_position)


## Too far to leap, or no way out: is simply there again, behind the player.
func _warp() -> void:
	global_position = _slot_point()
	velocity = Vector3.ZERO
	_before = global_position
	_stuck = 0.0
	_hops = 0
	reset_physics_interpolation()


func _go_away() -> Vector3:
	if _leap_wait > 0.0:
		return Vector3.ZERO
	var away := _flat(global_position - _middle())
	if away.length() > 45.0:
		queue_free()
		return Vector3.ZERO
	away = away.normalized() if away.length() > 0.1 else global_basis.z
	_leap_wait = 0.5
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		if _leap(global_position + away.rotated(Vector3.UP, turn) * 26.0):
			break
	return Vector3.ZERO


# --- small things ------------------------------------------------------------------------------

func _face(way: Vector3, delta: float) -> void:
	if _flat(way).length() > 0.05:
		rotation.y = rotate_toward(rotation.y, _yaw(way), _turn * delta)


func _yaw(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)


## The ground at that place near its height. Looks below a ceiling first.
func _ground(at: Vector3) -> Vector3:
	for above: float in [2.0, 8.0, 25.0]:
		var ground := _hit(at + Vector3.UP * above, at + Vector3.DOWN * 25.0)
		if ground != Vector3.INF:
			return ground
	return Vector3.INF


func _hit(from: Vector3, to: Vector3, mask := WORLD) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.INF)
