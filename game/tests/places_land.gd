extends Node3D
## The real land without water, light and sky.

var terrain: Node3D


func build() -> void:
	terrain = load("res://world/terrain.gd").new()
	add_child(terrain)
	terrain.build()
