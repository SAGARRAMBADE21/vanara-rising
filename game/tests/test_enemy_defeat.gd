extends "res://tests/fixtures/enemies/enemy_test.gd"


func run() -> void:
	var fallen: Array[Array] = []
	var items: Array[Array] = []
	var shard: Array[Array] = [[&"ember_shard", 1]]
	var nothing: Array[Array] = []
	events.actor_defeated.connect(func(kind: StringName, id: StringName) -> void: fallen.append([kind, id]))
	events.item_collected.connect(func(id: StringName, amount: int) -> void: items.append([id, amount]))
	for with_reward: bool in [true, false]:
		fallen.clear()
		items.clear()
		fresh()
		var foe := enemy(&"brute", Vector3.ZERO, 0.0, &"brute_grove")
		foe.reward = with_reward
		var hero := fighter(Vector3(0.0, 0.0, -4.0))
		var out: Array[Node] = []
		foe.out_of_fight.connect(func(who: Node) -> void: out.append(who))
		await reaches(foe, TELEGRAPH, 15.0)
		strike(hero, foe, 100.0)
		check(foe.brain.state != DEFEATED, "armour takes a part of the blow")
		var before := flat(foe, hero)
		strike(hero, foe, 5000.0, 0.0, true)
		strike(hero, foe, 5000.0)
		foe.combatant.defeated.emit()
		foe.combatant.staggered.emit(1.0)
		check(foe.brain.state == DEFEATED, "it is defeated and stays so")
		check(out == ([foe] as Array[Node]), "out_of_fight once")
		check(fallen == ([[&"brute", &"brute_grove"]] as Array[Array]), "actor_defeated once")
		check(items == (shard if with_reward else nothing), "shard with reward %s" % with_reward)
		check(not foe.is_in_group(&"combatant") and foe.collision_layer == 0, "nobody can hit or target it")
		check(foe.find_children("*", "CPUParticles3D", true, false).size() == 1, "ash")
		check(not foe.executor.busy(), "its attack is over")
		await ticks(110)
		check(is_instance_valid(foe), "still there after 1.8 s")
		check(flat(foe, hero) > before + 0.2, "the last blow throws it back")
		await ticks(15)
		check(not is_instance_valid(foe), "gone after 2 s")
	finish("enemy_defeat")
