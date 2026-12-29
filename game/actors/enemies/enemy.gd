class_name Enemy
extends CharacterBody3D
## Every kind of enemy. Set `kind` and `encounter_id` before adding it to the scene.
## The numbers come from res://data/enemies.json, the decisions from EnemyBrain.

## Emitted once, when it can no longer fight.
signal out_of_fight(enemy: Enemy)

const DATA_PATH := "res://data/enemies.json"
const TICK := 1.0 / 60.0  # Attack data counts in physics ticks.
const GRAVITY := 24.0
const ACCELERATION := 22.0
const APART := 1.4
const NEAR := 5.0
const NEAR_EVERY := 10
const DEEPEST_DROP := 3.0
const REPATH := 0.4
const ASH_SECONDS := 2.0
const LOST_DEPTH := 60.0
const ATTACK_FIELDS: Array[StringName] = [
	&"id", &"windup", &"active", &"recovery", &"damage", &"stamina", &"reach", &"radius",
	&"knockback", &"poise", &"heavy", &"parryable", &"anim", &"lunge",
]

static var _kinds: Dictionary = {}

var kind: StringName
var encounter_id: StringName
var reward := true

var data: Dictionary
var home: Vector3
var model: CharacterModel
var combatant := EnemyCombatant.new()
var executor := EnemyStrike.new()
var attacks: Dictionary[String, AttackDef] = {}
var senses: EnemySenses
var brain: EnemyBrain
var random := RandomNumberGenerator.new()

var _at_home := false
var _floor_y := 0.0  # Height of the last ground under its feet
var _wish := Vector3.ZERO  # The wanted velocity for this tick
var _walk := Vector3.ZERO
var _push := Vector3.ZERO
var _lunge := 0.0
var _lunge_until := 0.0
var _look := Vector3.ZERO
var _path := PackedVector3Array()
var _path_goal: Vector3
var _path_age := INF
var _near: Array = []  # Everybody who could come too close before the next count
var _until_count := 0
var _detour := 0.0
var _detour_side := 1.0
var _stuck_at: Vector3
var _stuck_for := 0.0
var _gone_in := ASH_SECONDS


static func kinds() -> Dictionary:
	if _kinds.is_empty():
		_kinds = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return _kinds


func _ready() -> void:
	data = kinds()[String(kind)]
	random.randomize()
	model = CharacterModel.new()
	add_child(model)
	model.setup(StringName(data.model))
	model.scale = Vector3.ONE * data.scale
	var shape: CapsuleShape3D = $Shape.shape
	shape.radius = data.radius
	shape.height = data.height
	$Shape.position.y = data.height * 0.5
	combatant.name = "Combatant"
	combatant.team = StringName(data.team)
	combatant.max_health = data.health
	combatant.max_poise = data.poise
	combatant.surface = StringName(data.surface)
	combatant.armour = data.armour
	combatant.behind = data.get("behind", 0.0)
	combatant.least = data.health * data.get("yields", 0.0)
	add_child(combatant)
	combatant.staggered.connect(_on_staggered)
	combatant.defeated.connect(fall)
	combatant.pushed.connect(func(push: Vector3) -> void: _push = push)
	add_child(executor)
	executor.setup(self, combatant, model)
	for attack: Dictionary in data.attacks + data.get("second", {}).get("attacks", []):
		var def := AttackDef.new()
		for field in ATTACK_FIELDS:
			def.set(field, attack[field])
		attacks[attack.id] = def
	senses = EnemySenses.new(self)
	brain = load("res://actors/enemies/%s.gd" % data.get("brain", "enemy_brain")).new(self)
	Events.combat_outcome.connect(_on_combat_outcome)


func _exit_tree() -> void:
	brain.left()
	var found := get_tree().get_first_node_in_group(AttackDirector.GROUP) as AttackDirector
	if found:
		found.release(self)
		found.leave_side(self)


func get_combatant() -> Combatant:
	return combatant


func director() -> AttackDirector:
	return AttackDirector.of(self)


func pack_mate(other: Enemy) -> bool:
	return other != null and other != self and other.kind == kind and other.encounter_id == encounter_id


# What the brain asks for, once per tick

func move_to(point: Vector3, speed: float) -> void:
	var way := _next_point(point) - global_position
	way.y = 0.0
	if way.length() < 0.25:
		return
	_wish = way.normalized() * minf(speed, way.length() * 4.0)
	_look = _wish


func face(point: Vector3) -> void:
	_look = (point - global_position) * Vector3(1.0, 0.0, 1.0)


## Straight ahead, but not past the place where the weapon meets the target.
func lunge(speed: float, until: float) -> void:
	_lunge = speed
	_lunge_until = until


## Off the ground, to land again after `seconds`.
func jump(seconds: float) -> void:
	velocity.y = GRAVITY * seconds * 0.5


## The clear sign before a blow, beside the pose: the event for the interface, a glint and a cry.
func warn(def: AttackDef) -> void:
	model.flash(Color(1.0, 0.35, 0.15) if def.heavy else Color(1.0, 0.9, 0.6), 0.15)
	Events.telegraph.emit(self, def.windup * TICK, def.heavy)
	Events.sfx.emit(StringName(data.voice), global_position)


# What the brain and the senses want to know

func forward() -> Vector3:
	return -global_basis.z


func eye() -> Vector3:
	return global_position + Vector3.UP * data.height * 0.85


## The middle of a fighter, where an enemy looks.
static func chest(body: Node3D) -> Vector3:
	return body.global_position + Vector3.UP * 1.2


## Whether no wall stands between the two.
func clear_to(body: Node3D) -> bool:
	return ray(eye(), chest(body), EnemySenses.WALLS).is_empty()


func from_home() -> float:
	return flat_distance(home)


func flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func facing(point: Vector3) -> bool:
	var way := (point - global_position) * Vector3(1.0, 0.0, 1.0)
	return way.length() < 0.1 or way.angle_to(forward()) < 0.35


func ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


## The furthest place on the way there where a fighter can stand, or its own.
func footing(offset: Vector3) -> Vector3:
	for share: float in [1.0, 0.6, 0.3]:
		var point := global_position + offset * share
		if _ground_at(point) and ray(eye(), point + Vector3.UP, EnemySenses.WALLS).is_empty():
			var start := point + Vector3.UP * _rise(flat_distance(point))
			return ray(start, start + Vector3.DOWN * 10.0, EnemySenses.WALLS).position
	return global_position


## Out of the fight without a defeat. It stays where it is until leave() is called.
func kneel() -> void:
	_gone_in = INF
	remove_from_group(&"combatant")
	add_to_group(&"hidden_in_cinematics")
	model.hold(&"down")


func leave() -> void:
	_gone_in = minf(_gone_in, ASH_SECONDS)


## Turns to ash.
func fall() -> void:
	if brain.state in EnemyBrain.OVER:
		return
	brain.go(EnemyBrain.State.DEFEATED)
	combatant.immune = true
	remove_from_group(&"combatant")
	collision_layer = 0
	model.act(&"down", ASH_SECONDS + 0.5)
	_scatter_ash()
	Events.sfx.emit(&"ember_burst", global_position)
	Events.actor_defeated.emit(kind, encounter_id)
	if reward:
		Events.item_collected.emit(&"ember_shard", 1)
	out_of_fight.emit(self)


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():  # Taken away earlier in this tick. It must not land one more blow.
		return
	if not _at_home:  # The spawner may place it after adding it.
		_at_home = true
		home = global_position
		_floor_y = home.y
	if brain.state in EnemyBrain.OVER:
		brain.after(delta)
		_fade(delta)
		return
	_wish = Vector3.ZERO
	_look = Vector3.ZERO
	_lunge = 0.0
	_path_age += delta
	senses.update(delta)
	brain.tick(delta)
	_move(delta)
	if _look.length() > 0.05:
		rotation.y = rotate_toward(rotation.y, atan2(-_look.x, -_look.z), data.turn * delta)
	executor.tick()
	model.set_motion(Vector2(velocity.x, velocity.z).length(), is_on_floor())


func _move(delta: float) -> void:
	_walk = _walk.move_toward(_around_wall(_wish, delta), ACCELERATION * delta)
	_push = _push.move_toward(Vector3.ZERO, 14.0 * delta)
	var flat := _walk + _push
	if _lunge > 0.0 and not (senses.target and flat_distance(senses.lead()) < _lunge_until):
		flat += forward() * _lunge
	_step(_apart(flat), delta)
	if global_position.y < home.y - LOST_DEPTH:
		# Out of the world, for example because the ground was not loaded yet. Its encounter must stay winnable.
		global_position = home
		velocity = Vector3.ZERO
		reset_physics_interpolation()


## The navigation map when there is one that covers the way, otherwise straight on.
func _next_point(goal: Vector3) -> Vector3:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0 or NavigationServer3D.map_get_regions(map).is_empty():
		return goal
	if _path_age > REPATH or _path_goal.distance_to(goal) > 1.0:
		_path_age = 0.0
		_path_goal = goal
		_path = NavigationServer3D.map_get_path(map, global_position, goal, true)
		if _path.size() < 2 or flat_distance(_path[0]) > 2.0 or _path[-1].distance_to(goal) > 2.0:
			_path.clear()
	while _path.size() > 1 and flat_distance(_path[0]) < 0.5:
		_path.remove_at(0)
	return goal if _path.size() < 2 else _path[0]


## Follows a wall that stands in the way, on one side until it is past it.
func _around_wall(wish: Vector3, delta: float) -> Vector3:
	_detour -= delta
	if wish.length() < 0.1:
		_stuck_for = 0.0
		return wish
	if not is_on_wall():
		return wish
	var wall := get_wall_normal() * Vector3(1.0, 0.0, 1.0)
	if wall.length() < 0.1 or wish.normalized().dot(wall.normalized()) > -0.2:
		return wish
	var along := wall.normalized().cross(Vector3.UP)
	if _detour <= 0.0:
		_detour_side = 1.0 if wish.dot(along) >= 0.0 else -1.0
		_stuck_at = global_position
		_stuck_for = 0.0
	_detour = 1.0
	_stuck_for += delta
	if _stuck_for > 1.0:
		if flat_distance(_stuck_at) < 0.4:
			_detour_side = -_detour_side
		_stuck_at = global_position
		_stuck_for = 0.0
	return along * _detour_side * wish.length()


## Keeps its distance from the others: it goes no nearer than allowed, and moves off when it already is.
func _apart(flat: Vector3) -> Vector3:
	var here := global_position
	_until_count -= 1
	if _until_count <= 0:
		_until_count = NEAR_EVERY
		_near.clear()
		for body: Node3D in get_tree().get_nodes_in_group(&"combatant"):
			if body != self and here.distance_squared_to(body.global_position) < NEAR * NEAR:
				_near.append(body)
	var away := Vector3.ZERO
	for body in _near:
		if not is_instance_valid(body) or not body.is_in_group(&"combatant"):
			continue
		var gap: Vector3 = here - body.global_position
		if absf(gap.y) > 2.0:
			continue
		gap.y = 0.0
		var wanted: float = maxf(APART, data.radius + body.data.radius) if body is Enemy else data.radius + 0.5
		if gap.length() >= wanted:
			continue
		if gap.length() < 0.01:
			gap = Vector3.RIGHT.rotated(Vector3.UP, get_instance_id() % 7)
		var out := gap.normalized()
		away += out * (wanted - gap.length()) * 12.0
		if body is Enemy:
			flat += out * maxf(-flat.dot(out), 0.0)
	return flat + away.limit_length(6.0)


## Nothing it does, not even a lunge, a blow it takes or a jump, carries it over a deep drop.
func _step(flat: Vector3, delta: float) -> void:
	flat = _off_the_edge(flat)
	velocity = Vector3(flat.x, velocity.y - GRAVITY * delta, flat.z)
	var before := global_position
	move_and_slide()
	if is_on_floor():
		_floor_y = global_position.y
	elif not _ground_at(global_position) and _ground_at(before):
		# A wall or a corner turned it towards the edge.
		global_position = Vector3(before.x, global_position.y, before.z)
		_walk = Vector3.ZERO


func _off_the_edge(flat: Vector3) -> Vector3:
	var way := flat
	if is_on_wall() and flat.dot(get_wall_normal()) < 0.0:  # It will slide along, so that is the way to look.
		way = flat.slide((get_wall_normal() * Vector3(1.0, 0.0, 1.0)).normalized())
	if way.length() < 0.05 or _ground_ahead(way):
		return flat
	for angle: float in [0.7, -0.7, 1.2, -1.2]:
		var other := flat.rotated(Vector3.UP, angle * _detour_side) * cos(angle)
		if _ground_ahead(other):
			return other
	_walk = Vector3.ZERO
	return Vector3.ZERO


func _ground_ahead(way: Vector3) -> bool:
	var reach: Vector3 = way.normalized() * (data.radius + 0.45)
	return _ground_or_wall(reach * 0.5) and _ground_or_wall(reach)


func _ground_or_wall(offset: Vector3) -> bool:
	if _ground_at(global_position + offset):
		return true
	# Rising ground can hide the start of the ray. That is a wall, not a drop.
	var middle: Vector3 = global_position + Vector3.UP * data.height * 0.5
	var start := global_position + offset + Vector3.UP * _rise(offset.length())
	return not ray(middle, start, EnemySenses.WALLS).is_empty()


## How much higher than its feet the ground can be at this distance and still be climbed. Whatever is above that,
## or above its head, is a roof.
func _rise(distance: float) -> float:
	var step: float = data.radius * (1.0 - cos(floor_max_angle))  # The round foot of the capsule goes up this much.
	return minf(distance * tan(floor_max_angle) + step, data.height)


## Whether there is ground to stand on here, measured from where it last stood and not from where it is falling.
func _ground_at(point: Vector3) -> bool:
	var start := point + Vector3.UP * _rise(flat_distance(point))
	var hit := ray(start, Vector3(point.x, _floor_y - DEEPEST_DROP, point.z), EnemySenses.WALLS)
	return not hit.is_empty() and (hit.position.y > _floor_y - 0.5 or hit.normal.angle_to(Vector3.UP) <= floor_max_angle)


func _on_combat_outcome(outcome: Dictionary) -> void:
	if brain.state in EnemyBrain.OVER or outcome.result in [&"ignored", &"dodged"]:
		return
	var attacker := instance_from_id(outcome.attacker_id) as Node3D
	if outcome.target_id == get_instance_id():
		if EnemySenses.standing(attacker):
			senses.note(attacker.get_instance_id(), attacker.global_position)
		brain.provoked()
		if outcome.result == &"hit":
			model.flash(Color.WHITE, 0.1)
			if brain.state not in EnemyBrain.ATTACKING and brain.state != EnemyBrain.State.STAGGERED:
				model.act(&"hit", 0.3)
	elif attacker != self and global_position.distance_to(outcome.position) < EnemySenses.HEARING:
		if not senses.has_lead():
			senses.note(EnemySenses.NOISE, outcome.position)


func _on_staggered(seconds: float) -> void:
	if brain.state in EnemyBrain.OVER:
		return
	brain.stagger(seconds)
	model.act(&"hit", seconds)


func _fade(delta: float) -> void:
	_gone_in -= delta
	_push = _push.move_toward(Vector3.ZERO, 14.0 * delta)  # The last blow still throws it back.
	_step(_push, delta)
	for mesh in model.meshes:
		mesh.transparency = clampf(1.0 - _gone_in / (ASH_SECONDS * 0.6), 0.0, 1.0)
	if _gone_in <= 0.0:
		queue_free()


func _scatter_ash() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	var flake := BoxMesh.new()
	flake.size = Vector3.ONE * 0.05
	flake.material = material
	var ash := CPUParticles3D.new()
	ash.mesh = flake
	ash.amount = 12 if Settings.get_value("reduced_detail") else 32
	ash.lifetime = ASH_SECONDS * 0.8
	ash.one_shot = true
	ash.explosiveness = 0.5
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ash.emission_sphere_radius = data.radius * 1.4
	ash.position.y = data.height * 0.4
	ash.direction = Vector3.UP
	ash.spread = 50.0
	ash.gravity = Vector3(0.3, 1.2, 0.0)
	ash.initial_velocity_min = 0.4
	ash.initial_velocity_max = 1.4
	ash.color_ramp = Gradient.new()
	ash.color_ramp.colors = PackedColorArray([Color("ff9a3c"), Color("3a3533")])
	add_child(ash)
	ash.emitting = true
