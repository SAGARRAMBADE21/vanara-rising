extends "res://tests/fixtures/enemies/enemy_test.gd"


func run() -> void:
	var kinds: Dictionary = load("res://actors/enemies/enemy.gd").kinds()
	for kind in ["raider", "spear", "brute", "shade_wolf"]:
		check(kinds.has(kind), "%s is in enemies.json" % kind)
	for kind: String in kinds:
		var data: Dictionary = kinds[kind]
		check(data.health > 0.0 and data.armour >= 0.0 and data.armour < 1.0, "%s health and armour" % kind)
		check(data.run > data.walk and data.walk > 0.0, "%s speeds" % kind)
		check(data.height >= data.radius * 2.0, "%s capsule" % kind)
		for attack: Dictionary in data.attacks:
			var least := 40 if attack.heavy else 24
			var most := 56 if attack.heavy else 34
			check(attack.windup >= least and attack.windup <= most, "%s windup %d" % [attack.id, attack.windup])
			check(attack.recovery >= 24, "%s leaves an opening" % attack.id)
			check(attack.range[0] < attack.range[1], "%s range" % attack.id)
	# Every attack connects with somebody who stands still, at its longest and at its shortest range.
	for kind: String in ["raider", "spear", "brute", "shade_wolf"]:
		for attack: Dictionary in kinds[kind].attacks:
			for distance: float in [attack.range[1], maxf(attack.range[0], kinds[kind].radius + 0.5)]:
				await _connects(kind, attack, distance)
	finish("enemy_data")


func _connects(kind: StringName, attack: Dictionary, distance: float) -> void:
	fresh()
	var hero := fighter(Vector3(0.0, 0.0, -distance - 0.02 if attack.range[0] == distance else -distance + 0.02))
	var foe := enemy(kind, Vector3.ZERO)
	foe.data = foe.data.duplicate()
	foe.data.attacks = [attack]
	foe.data.ring = distance
	var health: float = hero.combatant.health
	await reaches(foe, TELEGRAPH, 12.0)
	var from := flat(foe, hero)
	await reaches(foe, RECOVER, 3.0)
	check(hero.combatant.health < health, "%s reaches its target from %.1f m" % [attack.id, from])
