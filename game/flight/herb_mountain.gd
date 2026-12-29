extends Node3D
## The mountain of herbs that he carries in the vision.

const HerbMountainLook := preload("res://flight/looks/herb_mountain_look.gd")

var _look := HerbMountainLook.new()


func _ready() -> void:
	add_child(_look)
	_look.build()
	hide()


## 0 when it is not there, 1 when he carries it. `part` is where the vision begins and ends.
func amount_at(distance: float, part: Vector2) -> float:
	return smoothstep(part.x + 150.0, part.x + 450.0, distance) * (1.0 - smoothstep(part.y - 300.0, part.y - 60.0, distance))


func carry(amount: float, palm: Vector3, facing: Basis) -> void:
	visible = amount > 0.01
	if visible:
		global_transform = Transform3D(facing.scaled(Vector3.ONE * amount), palm)
