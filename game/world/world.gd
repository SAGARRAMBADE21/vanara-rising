class_name GameWorld
extends Node3D
## Puts the land together.

var terrain: WorldTerrain
var water: WorldWater
var moods: Moods


func _ready() -> void:
	terrain = WorldTerrain.new()
	add_child(terrain)
	terrain.build()
	water = WorldWater.new()
	add_child(water)
	water.build(terrain)
	moods = Moods.new()
	add_child(moods)
	moods.change(&"dawn", 0.0)
