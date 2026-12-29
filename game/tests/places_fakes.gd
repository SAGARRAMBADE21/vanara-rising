extends RefCounted
## Stand-ins for what is not on main yet, as docs/contracts.md describes it, and flat ground for speed.


class FakePlayer extends CharacterBody3D:
	var control := true
	var yaw := 0.0

	func _init() -> void:
		add_to_group("player")

	func teleport(at: Vector3, new_yaw: float) -> void:
		position = at
		yaw = new_yaw

	func set_control(on: bool) -> void:
		control = on


class FlatTerrain extends Node3D:
	var info := {"places": {}}

	func height_at(_x: float, _z: float) -> float:
		return 10.0


class FlatWorld extends Node3D:
	var terrain := FlatTerrain.new()

	func _init() -> void:
		add_child(terrain)
