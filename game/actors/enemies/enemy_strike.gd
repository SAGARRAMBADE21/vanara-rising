class_name EnemyStrike
extends StrikeExecutor
## Keeps blows from landing through walls. To be dropped when StrikeExecutor looks for cover itself, see review/tasks.md.


func _contact(target: Node3D, point: Vector3) -> void:
	if (_body as Enemy).clear_to(target):
		super(target, point)
