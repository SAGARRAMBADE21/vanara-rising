extends CharacterBody3D
## What the flight needs of the player, and gravity to show when somebody forgets to hold him.

var control := true
var yaw := 0.0


func _ready() -> void:
	add_to_group(&"player")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	move_and_slide()


func set_control(enabled: bool) -> void:
	control = enabled


func teleport(to: Vector3, direction: float) -> void:
	global_position = to
	yaw = direction
	velocity = Vector3.ZERO
