class_name WatcherBrain
extends BossBrain
## Its white eyes show the next attack: narrow for a sweep, wide for a slam.

const OPEN := Vector3(1.0, 0.7, 1.0)
const LOOKS := {"narrow": Vector3(1.3, 0.18, 1.0), "wide": Vector3(1.6, 1.6, 1.0)}
const CLOSED := Vector3(1.0, 0.02, 1.0)

var eyes: Array[MeshInstance3D] = []


func _init(enemy: Enemy) -> void:
	super(enemy)
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.26
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color.WHITE
	ball.material = white
	for side: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = ball
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.scale = OPEN
		enemy.add_child(eye)
		eyes.append(eye)


func tick(delta: float) -> void:
	super(delta)
	var head := _enemy.model.bone_position(&"head") if _enemy.model.skeleton else _enemy.eye()
	for i in eyes.size():
		var side := _enemy.global_basis.x * (i * 2.0 - 1.0) * 0.28
		eyes[i].global_position = head + side + _enemy.forward() * _enemy.data.radius * 0.8


func go(next: State) -> void:
	super(next)
	var look := OPEN
	if state in [State.TELEGRAPH, State.STRIKE]:
		look = LOOKS[_attack.eyes]
	elif state in OVER:
		look = CLOSED
	for eye in eyes:
		eye.scale = look
