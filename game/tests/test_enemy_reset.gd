extends "res://tests/fixtures/enemies/boss_test.gd"
## Whoever is taken away before a physics tick does nothing in it any more. Each case runs once with
## and once without the removal, so it is certain that the blow was due in that very tick.

var blows: Array[StringName] = []


func run() -> void:
	listen()
	events.combat_outcome.connect(func(outcome: Dictionary) -> void:
		if outcome.result == &"hit":
			blows.append(outcome.strike))
	for removed: bool in [false, true]:
		for kind: String in load("res://actors/enemies/enemy.gd").kinds():
			await _blow(StringName(kind), "", removed)
		await _blow(&"vali", "vali_grab", removed)
		await _ring(removed)
		await _boulder(removed)
		await _phase(removed)
	finish("enemy_reset")


func _judge(what: String, removed: bool, came: bool) -> void:
	check(came != removed, "%s %s" % [what, "after the reset" if removed else "was due"])


## The target counts as a friend until the tick in which the weapon touches it.
func _blow(kind: StringName, id: String, removed: bool) -> void:
	fresh()
	var foe := enemy(kind, Vector3.ZERO)
	foe.brain.set("_called", true)
	only(foe, [id if id else foe.data.attacks[0].id])
	var hero := fighter(Vector3(0.0, 0.0, -4.5))
	await reaches(foe, TELEGRAPH, 15.0)
	hero.combatant.team = foe.combatant.team
	var touches := func() -> bool:
		return foe.executor.phase() == &"active" and foe.executor._sweep(foe.executor._from, foe.executor._weapon_position()).has(hero)
	check(await until(touches, 3.0), "%s reaches its target" % kind)
	hero.combatant.team = &"vanara"
	blows.clear()
	if removed:
		foe.queue_free()
	await ticks(1)
	_judge("a blow of %s %s" % [kind, id], removed, not blows.is_empty())


func _ring(removed: bool) -> void:
	fresh()
	var foe := enemy(&"vali", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -5.0))
	await ticks(3)
	foe.set_physics_process(false)
	hero.combatant.team = foe.combatant.team
	var ring: Node3D = load("res://actors/enemies/shock_ring.gd").new()
	ring.source = foe
	ring.wave = attack_named(foe, "vali_slam").ring
	world.add_child(ring)
	ring.global_position = foe.global_position
	check(await until(func() -> bool: return ring._touches(hero), 2.0), "the ring reaches its target")
	hero.combatant.team = &"vanara"
	blows.clear()
	if removed:
		foe.queue_free()
	await ticks(1)
	_judge("the ring", removed, not blows.is_empty())


## In the last tick of its flight.
func _boulder(removed: bool) -> void:
	fresh()
	var foe := enemy(&"vikataksha", Vector3.ZERO)
	var hero := fighter(Vector3(0.0, 0.0, -9.0))
	await ticks(3)
	foe.set_physics_process(false)
	var boulder: Node3D = load("res://actors/enemies/boulder.tscn").instantiate()
	world.add_child(boulder)
	boulder.global_position = Vector3(0.0, 1.5, -1.5)
	boulder.launch(foe, hero)
	blows.clear()
	check(await until(func() -> bool: return flat(boulder, hero) < 1.1, 2.0) and blows.is_empty(), "the boulder is about to hit")
	if removed:
		foe.queue_free()
	await ticks(1)
	_judge("the boulder", removed, not blows.is_empty())


func _phase(removed: bool) -> void:
	fresh()
	var foe := enemy(&"vali", Vector3.ZERO)
	fighter(Vector3(0.0, 0.0, -20.0))
	await reaches(foe, APPROACH, 5.0)
	await ticks(2)
	bar.clear()
	weaken(foe, 0.5)
	if removed:
		foe.queue_free()
	await ticks(1)
	_judge("the second phase", removed, said(&"phase") > 0)
