extends SceneTree
# Boulder against the real Combatant.
var scene; var boss; var player; var outs: Array = []; var ev
func fighter(layer: int, p: Vector3, parent: Node = root):
	var a = load("res://tests/fixtures/enemy_spawner/fighter.gd").new()
	a.collision_layer = layer; a.position = p
	if layer == 2: a.rotation.y = PI
	var c := CollisionShape3D.new(); var s := CapsuleShape3D.new(); s.radius = 0.42; c.shape = s; c.position.y = 1.0
	a.add_child(c); parent.add_child(a); return a
func throw_it(parent: Node = root):
	outs.clear(); player.combatant.revive(); boss.combatant.revive()
	var s = scene.instantiate(); parent.add_child(s)
	s.global_position = boss.global_position + Vector3.UP * 2; s.launch(boss, player); return s
func ticks(n: int):
	for i in n: await physics_frame
func gone(s) -> bool: return not is_instance_valid(s) or s.is_queued_for_deletion()
func parry(s):
	for i in 200:
		if gone(s) or s.global_position.distance_to(player.global_position + Vector3.UP) < 2.0: break
		await physics_frame
	player.combatant.set_guard(true); await physics_frame; player.combatant.set_guard(false)
func finish(s):
	for i in 260:
		if gone(s): return
		await physics_frame
	print("  !! never resolved")
func brief() -> Array: return outs.map(func(o): return [o.result, o.damage])
func _initialize():
	await process_frame
	ev = root.get_node("Events"); scene = load("res://actors/enemies/boulder.tscn")
	ev.combat_outcome.connect(func(o): outs.append(o))
	boss = fighter(4, Vector3.ZERO); player = fighter(2, Vector3(0,0,-12)); await ticks(2)
	print("--- A raider in the way of the return, x -0.9..0.9, z near player / middle / near boss")
	var bad := []; var n := 0
	for z in [-11.0, -6.0, -1.2]:
		for i in 10:
			var x: float = -0.9 + i * 0.2
			var r = fighter(4, Vector3(x,0,z)); await ticks(2)
			var s = throw_it(); await parry(s); await finish(s); n += 1
			if boss.combatant.health != 76 or r.combatant.health != 100 or outs.size() != 2: bad.append([x, z, brief()])
			r.free()
	print(n, " cases, wrong: ", bad)
	print("--- A2 four raiders in a row")
	var rs := []
	for z in [-9,-7,-5,-3]: rs.append(fighter(4, Vector3(0.1,0,z)))
	await ticks(2); var s = throw_it(); await parry(s); await finish(s)
	print(brief(), " raiders ", rs.map(func(r): return r.combatant.health)); for r in rs: r.free()
	print("--- B boss presses guard as the return arrives (must block, not counter)")
	s = throw_it(); boss.rotation.y = 0; await parry(s); await ticks(3); boss.combatant._stagger_left = 0; boss.combatant.set_guard(true); await finish(s); boss.combatant.set_guard(false); print(brief())
	print("--- C guard held long: block; facing away: hit; no stamina: block + stagger")
	s = throw_it(); player.combatant.set_guard(true); await finish(s); print(brief(), " stamina ", player.combatant.stamina); player.combatant.set_guard(false)
	player.rotation.y = 0; s = throw_it(); player.combatant.set_guard(true); await finish(s); print(brief()); player.combatant.set_guard(false); player.rotation.y = PI
	s = throw_it(); player.combatant.set_guard(true); player.combatant.stamina_rate = 0.0; player.combatant.stamina = 5.0; await finish(s); print(brief(), " staggered ", player.combatant.is_staggered()); player.combatant.set_guard(false)
	print("--- D last blow to the player: kneel emitted inside receive")
	var kneel := func(): ev.player_kneeling.emit()
	player.combatant.defeated.connect(kneel)
	s = throw_it(); player.combatant.health = 10.0; await finish(s); print(brief(), " health ", player.combatant.health); player.combatant.defeated.disconnect(kneel)
	print("--- E counter kills the boss, listener frees it at once")
	s = throw_it(); boss.combatant.health = 10.0; await parry(s); boss.combatant.defeated.connect(func(): boss.queue_free()); await finish(s); print(brief()); await ticks(2)
	boss = fighter(4, Vector3.ZERO); await ticks(2)
	print("--- F thrower freed by a listener during the parry")
	var kill := func(o): if o.result == &"parried": boss.free()
	s = throw_it(); ev.combat_outcome.connect(kill); await parry(s); await finish(s); print(brief()); ev.combat_outcome.disconnect(kill)
	boss = fighter(4, Vector3.ZERO); await ticks(2)
	print("--- G boss defeated in the air, body still there (2 s of ash)")
	s = throw_it(); boss.combatant.health = 0.0; boss.combatant._defeated = true; boss.collision_layer = 0; await finish(s); print(brief(), " player ", player.combatant.health)
	boss.collision_layer = 4
	print("--- H armour that extends Combatant")
	var gd := GDScript.new(); gd.source_code = "extends Combatant\nfunc receive(hit: Dictionary) -> StringName:\n\thit[\"damage\"] *= 0.5\n\treturn super(hit)\n"; gd.reload()
	var plain = boss.combatant; var arm = gd.new(); arm.team = &"rakshasa"; boss.add_child(arm); boss.combatant = arm; await ticks(1)
	s = throw_it(); await parry(s); await finish(s); print(brief(), " boss ", arm.health, " contact to centre ", snappedf(outs[-1].position.distance_to(Vector3(boss.global_position.x, outs[-1].position.y, boss.global_position.z)), 0.01), " body radius 0.42")
	boss.combatant = plain
	print("--- I thrower freed, boulder before / after it in the tree")
	for early in [true, false]:
		boss.free(); var first := Node3D.new(); root.add_child(first); boss = fighter(4, Vector3.ZERO); var last := Node3D.new(); root.add_child(last)
		player.position = Vector3(0,0,-60); await ticks(2)
		var k := GDScript.new(); k.source_code = "extends Node\nvar n := 5\nfunc _physics_process(_d):\n\tn -= 1\n\tif n == 0: get_parent().queue_free()\n"; k.reload()
		boss.add_child(k.new()); s = throw_it(first if early else last); await ticks(8); print("early " if early else "late ", "gone ", gone(s)); boss = fighter(4, Vector3.ZERO)
	quit()
