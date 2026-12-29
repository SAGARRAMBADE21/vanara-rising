class_name EnemyCombatant
extends Combatant
## A Combatant with armour, which takes its share of every hit.

var armour := 0.0


func receive(hit: Dictionary) -> StringName:
	hit["damage"] *= 1.0 - armour
	return super(hit)
