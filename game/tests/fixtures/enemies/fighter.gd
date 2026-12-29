extends CharacterBody3D
## Stands in for the player: a body with a real Combatant that does what the test tells it.

var combatant := Combatant.new()
var facing: Node3D  # Turns with this one.
var countering := false  # Presses guard again every tick.


func _init() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.42
	shape.position.y = 1.0
	add_child(shape)
	add_child(combatant)
	combatant.team = &"vanara"
	combatant.max_poise = 1000000.0
	add_to_group(&"combatant")
	add_to_group(&"player")


func get_combatant() -> Combatant:
	return combatant


func _physics_process(_delta: float) -> void:
	if is_instance_valid(facing):
		look_at(Vector3(facing.global_position.x, global_position.y, facing.global_position.z))
	if countering:
		combatant.set_guard(false)
		combatant.set_guard(true)
