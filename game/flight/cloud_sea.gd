extends Node3D
## The sea of clouds. A roof while he is below it in the storm, a golden land once he is through.

const CloudSeaLook := preload("res://flight/looks/cloud_sea_look.gd")
const LEVEL := 480.0

var _dark := 1.0
var _look := CloudSeaLook.new()


func _ready() -> void:
	# The waves stay where they are in the world, only the mesh moves, by whole cells.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_look)
	_look.build(Settings.get_value("reduced_detail") or Settings.get_value("quality") == "low")


func follow(at: Vector3, night: bool, delta: float) -> void:
	var cell: float = _look.CELL
	global_position = Vector3(snappedf(at.x, cell), LEVEL, snappedf(at.z, cell))
	_dark = move_toward(_dark, 1.0 if night else 0.0, delta * 0.3)
	_look.set_dark(_dark)
