extends SceneTree
## What the enemy tests share. A test overrides `run()` and ends with `finish(name)`.
## It starts itself once more with a fixed step, so minutes of game time pass in seconds.

const PATROL := 0
const INVESTIGATE := 1
const APPROACH := 2
const CIRCLE := 3
const TELEGRAPH := 4
const STRIKE := 5
const RECOVER := 6
const STAGGERED := 7
const DEFEATED := 8

var events: Node
var world: Node3D
var checks := 0
var failures := 0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("fixed"):
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--script", get_script().resource_path, "++", "fixed"], output, true)
		print(output[0])
		quit(code)
		return
	await process_frame
	events = root.get_node("Events")
	# No sound here: Godot reports a clip that still plays when a test quits as a leak.
	for link: Dictionary in events.sfx.get_connections():
		events.sfx.disconnect(link.callable)
	await run()


## The runner stops only the first of the two processes when a test hangs, so this one ends by itself.
func _process(_delta: float) -> bool:
	return Time.get_ticks_msec() > 170000


func run() -> void:
	pass


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failures += 1
		print("FAIL ", what)


func finish(title: String) -> void:
	if failures == 0:
		print("OK %s %d" % [title, checks])
	quit(1 if failures else 0)


## An empty world with a floor of `size` metres whose top is at y = 0.
func fresh(size := 200.0) -> void:
	if world:
		world.free()
	world = Node3D.new()
	root.add_child(world)
	if size > 0.0:
		block(Vector3(0.0, -0.5, 0.0), Vector3(size, 1.0, size))


func block(position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = position
	world.add_child(body)
	return body


func enemy(kind: StringName, position: Vector3, yaw := 0.0, encounter := &"test") -> CharacterBody3D:
	var made: CharacterBody3D = load("res://actors/enemies/enemy.tscn").instantiate()
	made.kind = kind
	made.encounter_id = encounter
	made.position = position
	made.rotation.y = yaw
	world.add_child(made)
	made.random.seed = 7 + world.get_child_count()
	return made


func fighter(position: Vector3, health := 100000.0) -> CharacterBody3D:
	var made: CharacterBody3D = load("res://tests/fixtures/enemies/fighter.gd").new()
	made.combatant.max_health = health
	made.position = position
	world.add_child(made)
	return made


## A blow of the fighter, with the outcome everybody hears about.
func strike(attacker: Node3D, target: Node3D, damage: float, poise := 0.0, heavy := false) -> StringName:
	var def: Resource = load("res://combat/attack_def.gd").new()
	def.id = &"test_blow"
	def.damage = damage
	def.poise = poise
	def.heavy = heavy
	var hit := {"attacker": attacker.get_combatant(), "strike": def, "damage": damage, "position": target.global_position}
	var result: StringName = target.get_combatant().receive(hit)
	events.combat_outcome.emit({
		"attacker_id": attacker.get_instance_id(), "target_id": target.get_instance_id(), "strike": def.id, "tick": 0,
		"position": target.global_position, "surface": &"flesh", "result": result, "damage": hit.damage, "heavy": heavy,
	})
	return result


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


## Waits until `wanted` returns true. Answers false after `seconds` of game time.
func until(wanted: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if wanted.call():
			return true
		await physics_frame
	return wanted.call()


func reaches(who: Node, state: int, seconds: float) -> bool:
	return await until(func() -> bool: return who.brain.state == state, seconds)


func flat(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
