extends Camera3D
## Behind him and a little below. Wider at speed.

const BACK := 11.0
const BELOW := 1.8
const AHEAD := 24.0
const CALM_FOV := 66.0
const FAST_FOV := 86.0
const CATCH_UP := 8.0

var _offset := Vector2.ZERO
var _shake := 0.0
var _phase := 0.0


func _ready() -> void:
	top_level = true
	near = 0.1
	far = 9000.0
	fov = CALM_FOV
	Events.camera_shake.connect(_on_shake)


func place(frame: Transform3D) -> void:
	_offset = Vector2.ZERO
	_shake = 0.0
	fov = CALM_FOV
	follow(0.0, frame, Vector2.ZERO, 0.0)


## `hurry` is 0 at the lowest speed and 1 at the highest.
func follow(delta: float, frame: Transform3D, offset: Vector2, hurry: float) -> void:
	var calm: bool = Settings.get_value("reduced_motion")
	_offset = offset + (_offset - offset) * exp(-CATCH_UP * delta)
	fov = CALM_FOV if calm else lerpf(fov, lerpf(CALM_FOV, FAST_FOV, clampf(hurry, 0.0, 1.0)), 1.0 - exp(-2.5 * delta))
	var eye := frame * Vector3(_offset.x, _offset.y - BELOW, BACK)
	var aim := frame * Vector3(offset.x, offset.y + 0.6, -AHEAD)
	var bank := 0.0 if calm else (_offset.x - offset.x) * 0.014
	global_transform = Transform3D(Basis.looking_at(aim - eye, frame.basis.y) * Basis(Vector3.BACK, bank) * _shake_basis(delta), eye)


func _on_shake(strength: float) -> void:
	if current and Settings.get_value("camera_shake"):
		_shake = clampf(_shake + strength, 0.0, 1.0)


func _shake_basis(delta: float) -> Basis:
	if not Settings.get_value("camera_shake"):
		_shake = 0.0
	if _shake == 0.0:
		return Basis.IDENTITY
	_phase += delta * 83.0
	var kick := Vector3(sin(_phase), cos(_phase * 0.8), 0.0) * _shake * 0.02
	_shake = move_toward(_shake, 0.0, delta * 2.0)
	return Basis.from_euler(kick)
