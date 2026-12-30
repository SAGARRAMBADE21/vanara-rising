class_name EnemyStrike
extends StrikeExecutor
## A throw uses the swing animation. Only its projectile may land a blow.


func _contact(target: Node3D, point: Vector3) -> void:
	if _def.damage > 0.0:
		super(target, point)
