extends Area3D
## Something the player can use. The player finds it on layer 5 and calls interact().

signal used(player: Node3D)

const LAYER := 1 << 4

var interact_id: StringName
var prompt := ""


func _init(id: StringName, text: String, reach := 2.2) -> void:
	interact_id = id
	prompt = text
	monitoring = false
	collision_layer = 0
	collision_mask = 0
	var sphere := SphereShape3D.new()
	sphere.radius = reach
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	shape.position.y = 1.0
	add_child(shape)


func enable(on: bool) -> void:
	collision_layer = LAYER if on else 0
	if on:
		add_to_group("interactable")
	elif is_in_group("interactable"):
		remove_from_group("interactable")


func interact(player: Node3D) -> void:
	if is_in_group("interactable"):
		used.emit(player)
