extends "res://tests/fixtures/enemies/enemy_test.gd"
## What the boss tests share: the signals for the bar, and a boss that has only one attack.

const ROAR := 9
const YIELDED := 10

var bar: Array[Array] = []


func listen() -> void:
	events.boss_shown.connect(func(id: StringName, title: String) -> void: bar.append([&"shown", id, title]))
	events.boss_phase.connect(func(id: StringName, phase: int) -> void: bar.append([&"phase", id, phase]))
	events.boss_hidden.connect(func(id: StringName) -> void: bar.append([&"hidden", id]))


func said(what: StringName) -> int:
	return bar.filter(func(row: Array) -> bool: return row[0] == what).size()


func attack_named(foe: Node, id: String) -> Dictionary:
	for row: Dictionary in foe.data.attacks + foe.data.get("second", {}).get("attacks", []):
		if row.id == id:
			return row
	return {}


## Leaves it these attacks alone, whatever phase it is in. The others it has can still follow them.
func only(foe: Node, ids: Array) -> void:
	var rows: Array = foe.data.attacks + foe.data.get("second", {}).get("attacks", [])
	foe.data = foe.data.duplicate(true)
	foe.data.erase("second")
	foe.data.attacks = rows.duplicate(true)
	for row: Dictionary in foe.data.attacks:
		row.weight = 1 if row.id in ids else 0


## Takes its health down to this share of the most, without a blow.
func weaken(foe: Node, share: float) -> void:
	foe.combatant.health = foe.combatant.max_health * share
