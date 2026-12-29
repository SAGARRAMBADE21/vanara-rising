extends Node3D
## The coast of Lanka at the end of the way, with its small lights, and the sea before it.

const FarShoreLook := preload("res://flight/looks/far_shore_look.gd")

var _look := FarShoreLook.new()


func _ready() -> void:
	add_child(_look)
	_look.build()
	hide()
