class_name EnemyCombatant
extends Combatant
## A Combatant with armour, which takes its share of every hit. It can have a weak back, and a limit it never falls below.

const BACK := -0.5  # Cosine: 60 degrees to each side of straight behind.

var armour := 0.0
var behind := 0.0  # Multiplies a blow in the back, which armour doesn't soften. 0 is no weak back.
var least := 0.0  # Its health stops here.
var spent := false  # A blow would have taken it below its limit. Nothing hurts it any more.


func receive(hit: Dictionary) -> StringName:
	if behind > 0.0 and _in_the_back(hit["attacker"].get_parent()):
		hit["damage"] *= behind
	else:
		hit["damage"] *= 1.0 - armour
	var beyond: bool = least > 0.0 and hit["damage"] > 0.0 and hit["damage"] > health - least
	if beyond:
		hit["damage"] = maxf(health - least, 0.0)
	var result := super(hit)
	health = maxf(health, least)  # The subtraction can miss it by the last digit.
	if beyond and result == &"hit":
		spent = true
		immune = true
	return result


func _in_the_back(attacker: Node3D) -> bool:
	var body := get_parent() as Node3D
	var way := (attacker.global_position - body.global_position) * Vector3(1.0, 0.0, 1.0)
	return way.normalized().dot(-body.global_basis.z) < BACK
