class_name GameWorld
extends Node3D
## Puts the land together.

var terrain: WorldTerrain
var water: WorldWater
var plants: WorldPlants
var grass: WorldGrass
var moods: Moods


func _ready() -> void:
	add_to_group("world")
	terrain = WorldTerrain.new()
	add_child(terrain)
	terrain.build()
	add_child(Vista.new())
	water = WorldWater.new()
	add_child(water)
	water.build(terrain)
	plants = WorldPlants.new()
	add_child(plants)
	plants.build()
	grass = WorldGrass.new()
	add_child(grass)
	grass.build(terrain)
	moods = Moods.new()
	add_child(moods)
	moods.change(&"dawn", 0.0)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		RenderingServer.global_shader_parameter_set("world_eye", camera.global_position)
