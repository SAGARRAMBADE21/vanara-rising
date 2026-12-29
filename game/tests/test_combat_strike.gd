extends SceneTree
## Strikes against real bodies in the physics space: timing, claims, outcomes, cancels, frame rates.

var Executor: GDScript
var Model: GDScript
var checks := 0
var failed := 0
var outcomes: Array[Dictionary] = []


## A body the way the player and the enemies build it. It strikes in its own physics tick.
class Fighter extends CharacterBody3D:
	var combatant := Combatant.new()
	var executor: Node
	var model: Node3D
	var velocity_per_tick := Vector3.ZERO
	var on_tick := Callable()

	func get_combatant() -> Combatant:
		return combatant

	func _physics_process(_delta: float) -> void:
		global_position += velocity_per_tick
		if on_tick.is_valid():
			on_tick.call()
		executor.call(&"tick")


func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failed += 1
		print("FAIL ", what)


func ticks(count: int) -> void:
	for i in count:
		await physics_frame


func capsule() -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.height = 2.0
	shape.shape.radius = 0.42
	shape.position.y = 1.0
	return shape


func fighter(team: StringName, layer: int, at: Vector3, yaw := 0.0) -> Fighter:
	var made := Fighter.new()
	made.collision_layer = layer
	made.collision_mask = 0
	made.add_child(capsule())
	made.combatant.team = team
	made.add_child(made.combatant)
	made.model = Model.new()
	made.model.call(&"setup", &"test_no_such_model")
	made.add_child(made.model)
	made.executor = Executor.new()
	made.add_child(made.executor)
	made.executor.call(&"setup", made, made.combatant, made.model)
	made.add_to_group(&"combatant")
	made.position = at
	made.rotation.y = yaw
	root.add_child(made)
	return made


func strike() -> AttackDef:
	var def := AttackDef.new()
	def.id = &"light_1"
	def.stamina = 10.0
	def.reach = 1.2
	return def


func remove(gone: Array) -> void:
	for node: Node in gone:
		node.queue_free()
	await ticks(2)
	outcomes.clear()


func _initialize() -> void:
	await process_frame
	Executor = load("res://combat/strike_executor.gd")
	Model = load("res://actors/character_model.gd")
	root.get_node("Events").connect(&"combat_outcome", func(outcome: Dictionary) -> void: outcomes.append(outcome))
	await timing()
	await claims()
	await boundaries()
	await cancels()
	await sweeps()
	await frame_rates()
	if failed == 0:
		print("OK combat_strike ", checks)
	quit(1 if failed else 0)


func timing() -> void:
	var me := fighter(&"vanara", 2, Vector3.ZERO)
	var phases: Array[StringName] = []
	me.executor.connect(&"phase_changed", func(phase: StringName) -> void: phases.append(phase))
	await ticks(2)
	var def := strike()
	# Which ticks can touch: a foe is in the way for one tick only. Jolt shows a moved body to queries from the next tick on.
	for at in [11, 12, 16, 17]:
		var foe := fighter(&"rakshasa", 4, Vector3(0, 0, 50), PI)
		await ticks(2)
		outcomes.clear()
		me.combatant.revive()
		var calls := [0]
		me.on_tick = func() -> void:
			foe.global_position = Vector3(0, 0, -1.5) if calls[0] == at - 1 else Vector3(0, 0, 50)
			calls[0] += 1
		var wide := def.duplicate() as AttackDef
		wide.radius = 2.0
		check(me.executor.call(&"start", wide), "the strike starts")
		await ticks(40)
		var expected := 1 if at in [12, 16] else 0
		check(outcomes.size() == expected, "contact on tick %d gives %d, got %d" % [at, expected, outcomes.size()])
		if expected and outcomes:
			check(outcomes[0]["tick"] == at, "the outcome names tick %d" % at)
		me.on_tick = Callable()
		await remove([foe])

	phases.clear()
	me.combatant.revive()
	me.executor.call(&"start", def)
	check(not me.executor.call(&"start", def) and me.combatant.stamina == 90.0, "stamina is spent once, no second start")
	var lived := 0
	while me.executor.call(&"busy"):
		await physics_frame
		lived += 1
	check(lived == 33, "33 ticks long, got %d" % lived)
	check(phases == [&"windup", &"active", &"recovery", &"idle"], "phases in order: %s" % [phases])
	me.combatant.revive()
	me.combatant.spend_stamina(95.0)
	check(not me.executor.call(&"start", def) and me.combatant.stamina == 5.0, "no strike without stamina")
	var broken := strike()
	broken.active = 0
	me.combatant.revive()
	check(not me.executor.call(&"start", broken) and me.combatant.stamina == 100.0, "a strike without active ticks costs nothing")
	await remove([me])


func claims() -> void:
	var me := fighter(&"vanara", 2, Vector3.ZERO)
	var foe := fighter(&"rakshasa", 4, Vector3(0, 0, -1.5), PI)
	var other := fighter(&"rakshasa", 4, Vector3(-1.0, 0, -1.3), PI)
	var friend := fighter(&"vanara", 8, Vector3(1.0, 0, -1.3))
	other.combatant.surface = &"armor"
	for height in [0.6, 1.4]:
		var box := Area3D.new()
		box.collision_layer = 4
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		shape.position.y = height
		box.add_child(shape)
		foe.add_child(box)
	var landed: Array[Dictionary] = []
	me.executor.connect(&"landed", func(outcome: Dictionary) -> void: landed.append(outcome))
	await ticks(2)
	me.executor.set(&"power", 1.5)
	me.executor.call(&"start", strike())
	await ticks(36)
	check(outcomes.size() == 2, "one outcome for each foe, got %d" % outcomes.size())
	check(landed == outcomes, "landed and combat_outcome say the same")
	check(foe.combatant.health == 85.0 and other.combatant.health == 85.0, "each foe is hurt once, power counts")
	check(friend.combatant.health == 100.0 and me.combatant.health == 100.0, "friend and attacker are not touched")
	for outcome in outcomes:
		var hurt := foe if outcome["target_id"] == foe.get_instance_id() else other
		check(outcome["attacker_id"] == me.get_instance_id() and outcome["target_id"] == hurt.get_instance_id(), "ids of the bodies")
		check(outcome["result"] == &"hit" and outcome["damage"] == 15.0 and outcome["strike"] == &"light_1", "result, damage, strike")
		check(outcome["surface"] == hurt.combatant.surface and outcome["heavy"] == false, "surface and heavy")
		check((outcome["position"] as Vector3).distance_to(hurt.global_position + Vector3.UP * 1.2) < 0.6, "position is on the foe")
	me.executor.call(&"start", strike())
	await ticks(36)
	check(outcomes.size() == 4, "the next strike may touch them again")
	await remove([me, foe, other, friend])


## The same edges as in test_combat_combatant, through a real strike and with the attacker before and after the target in the tree.
func boundaries() -> void:
	for attacker_first in [true, false]:
		var foe: Fighter
		var me: Fighter
		if attacker_first:
			foe = fighter(&"rakshasa", 4, Vector3(0, 0, -1.6), PI)
			me = fighter(&"vanara", 2, Vector3.ZERO)
		else:
			me = fighter(&"vanara", 2, Vector3.ZERO)
			foe = fighter(&"rakshasa", 4, Vector3(0, 0, -1.6), PI)
		await ticks(2)
		var def := strike()
		def.radius = 1.5
		# Contact comes on tick 12. The press comes in the target's own turn, `early` ticks before.
		for row: Array in [["dodge", 1, &"hit"], ["dodge", 2, &"dodged"], ["guard", 9, &"parried"], ["guard", 10, &"blocked"], ["guard", 1, &"parried"]]:
			me.combatant.revive()
			foe.combatant.revive()
			outcomes.clear()
			var turn := [0]
			me.on_tick = func() -> void:
				if turn[0] == 12 - row[1]:
					if row[0] == "dodge":
						me.combatant.start_dodge()
					else:
						me.combatant.set_guard(true)
				turn[0] += 1
			foe.executor.call(&"start", def)
			await ticks(20)
			var name := "%s %d ticks before contact, attacker first %s" % [row[0], row[1], attacker_first]
			check(outcomes.size() == 1 and outcomes[0]["result"] == row[2], name + ": %s" % [outcomes])
			if row[2] == &"parried":
				check(not foe.executor.call(&"busy") and foe.combatant.is_staggered(), "a counter ends the attacker's strike")
			me.on_tick = Callable()
			foe.executor.call(&"cancel")
		# The dodge ends inside a long strike: its contact is used up all the same.
		me.combatant.revive()
		foe.combatant.revive()
		outcomes.clear()
		var long := def.duplicate() as AttackDef
		long.windup = 5
		long.active = 30
		me.combatant.start_dodge()
		foe.executor.call(&"start", long)
		await ticks(50)
		check(outcomes.size() == 1 and outcomes[0]["result"] == &"dodged", "a dodged strike does not touch later")
		await remove([me, foe])


func cancels() -> void:
	var me := fighter(&"vanara", 2, Vector3.ZERO)
	var foe := fighter(&"rakshasa", 4, Vector3(0, 0, -1.5), PI)
	var extra := fighter(&"rakshasa", 4, Vector3(-0.9, 0, -1.3), PI)
	await ticks(2)
	me.executor.call(&"start", strike())
	await ticks(6)
	me.executor.call(&"cancel")
	check(me.executor.call(&"phase") == &"idle" and not me.executor.call(&"busy"), "cancel goes to idle at once")
	await ticks(20)
	check(outcomes.is_empty(), "a cancelled strike touches nobody")
	check(me.executor.call(&"start", strike()), "a new strike starts after a cancel")
	await ticks(40)
	check(outcomes.size() == 2 and not me.executor.call(&"busy"), "and runs to its end")

	me.executor.call(&"start", strike())
	await ticks(4)
	me.combatant.stagger(0.2)
	check(not me.executor.call(&"busy"), "a stagger ends the strike")
	check(not me.executor.call(&"start", strike()), "no strike while staggered")
	await ticks(14)
	outcomes.clear()

	# A listener that cancels and starts anew in the middle of a tick.
	var wide := strike()
	wide.radius = 2.0
	var restart := func(_outcome: Dictionary) -> void:
		me.executor.call(&"cancel")
		me.executor.call(&"start", strike())
	me.executor.connect(&"landed", restart, CONNECT_ONE_SHOT)
	me.combatant.revive()
	me.executor.call(&"start", wide)
	await ticks(14)
	check(outcomes.size() == 1 and me.executor.call(&"phase") == &"windup", "the old strike stops, the new one begins at its start")
	me.executor.call(&"cancel")

	# Defeat in the middle of a strike.
	outcomes.clear()
	me.combatant.revive()
	me.executor.call(&"start", wide)
	await ticks(5)
	me.combatant.receive({"attacker": foe.combatant, "strike": strike(), "damage": 500.0, "position": Vector3.ZERO})
	await ticks(30)
	check(outcomes.is_empty() and not me.executor.call(&"busy"), "the defeated strike nobody")
	await remove([me, foe, extra])


## The cast in steps must find the same bodies as one capsule over the whole way.
func sweeps() -> void:
	var me := fighter(&"vanara", 2, Vector3(0, -20, 0))
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var foes: Array[Fighter] = []
	for i in 14:
		foes.append(fighter(&"rakshasa", 4, Vector3(random.randf_range(-4, 4), random.randf_range(-1, 1), random.randf_range(-4, 4))))
	await ticks(2)
	var space := me.get_world_3d().direct_space_state
	var ball := me.executor.get(&"_ball") as SphereShape3D
	ball.radius = 0.3
	var wrong := 0
	var found := 0
	for i in 400:
		var from := Vector3(random.randf_range(-5, 5), random.randf_range(0, 2), random.randf_range(-5, 5))
		var to := from + Vector3(random.randf_range(-4, 4), random.randf_range(-0.5, 0.5), random.randf_range(-4, 4))
		var touched: Dictionary = me.executor.call(&"_sweep", from, to)
		found += touched.size()
		var sizes: Array[int] = []
		for grown in [-0.03, 0.03]:
			var way := CapsuleShape3D.new()
			way.radius = 0.3 + grown
			way.height = from.distance_to(to) + way.radius * 2.0
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = way
			query.collision_mask = 4
			var up := (to - from).normalized()
			var side := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
			query.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
			sizes.append(space.intersect_shape(query).size())
		if touched.size() < sizes[0] or touched.size() > sizes[1]:
			wrong += 1
	check(found > 200 and wrong == 0, "the sweep agrees with a capsule: %d found, %d ways wrong" % [found, wrong])

	# So fast that no tick stands on the foe.
	await remove(foes)
	me.global_position = Vector3(0, 0, 0)
	var foe := fighter(&"rakshasa", 4, Vector3(0, 0, -12), PI)
	await ticks(2)
	var def := strike()
	def.radius = 0.2
	def.reach = -0.4  # no arc: the ball stays in the middle of the body
	me.executor.call(&"start", def)
	await ticks(12)
	me.velocity_per_tick = Vector3(0, 0, -8)
	await ticks(4)
	me.velocity_per_tick = Vector3.ZERO
	check(outcomes.size() == 1, "a fast weapon does not pass through, got %d" % outcomes.size())
	await remove([me, foe])


## A hand that moves with an animation, drawn at 30, 60 and 144 frames a second.
func frame_rates() -> void:
	var seen: Array = []
	for rate in [30, 60, 144]:
		Engine.max_fps = rate
		var me := fighter(&"vanara", 2, Vector3.ZERO)
		var foe := fighter(&"rakshasa", 4, Vector3(-0.3, 0, -1.9), PI)
		var skeleton := Skeleton3D.new()
		skeleton.name = "Skeleton"
		skeleton.add_bone("hand.R")
		me.model.add_child(skeleton)
		var clip := Animation.new()
		clip.length = 1.0
		var track := clip.add_track(Animation.TYPE_POSITION_3D)
		clip.track_set_path(track, NodePath("Skeleton:hand.R"))
		clip.position_track_insert_key(track, 0.0, Vector3(2.5, 1.2, 0.0))
		clip.position_track_insert_key(track, 1.0, Vector3(-3.5, 1.2, -0.6))
		var library := AnimationLibrary.new()
		library.add_animation(&"attack_1", clip)
		var player := AnimationPlayer.new()
		player.add_animation_library(&"", library)
		me.model.add_child(player)
		me.model.set(&"skeleton", skeleton)
		me.model.set(&"player", player)
		await ticks(5)
		outcomes.clear()
		var hands: Array[Vector3] = []
		me.executor.connect(&"phase_changed", func(_phase: StringName) -> void: hands.append(me.model.call(&"bone_position", &"hand_r")))
		var def := strike()
		def.radius = 0.2
		me.executor.call(&"start", def)
		await ticks(40)
		check(outcomes.size() == 1, "the hand touches once at %d frames, got %d" % [rate, outcomes.size()])
		if outcomes:
			seen.append([outcomes[0]["tick"], (outcomes[0]["position"] as Vector3).snappedf(0.001), foe.combatant.health,
					hands[1].snappedf(0.001), hands[2].snappedf(0.001)])
		await remove([me, foe])
	Engine.max_fps = 0
	check(seen.size() == 3 and seen[0] == seen[1] and seen[1] == seen[2], "the same at 30, 60 and 144 frames: %s" % [seen])
