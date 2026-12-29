class_name EnemyStrike
extends StrikeExecutor
## Keeps blows from landing through walls. To be dropped when StrikeExecutor looks for cover itself, see review/tasks.md.


func _contact(target: Node3D, point: Vector3) -> void:
	if _body.is_queued_for_deletion():  # Its first contact made the player kneel.
		return
	if _def.damage > 0.0 and (_body as Enemy).clear_to(target):  # A throw only shows the movement.
		super(target, point)
