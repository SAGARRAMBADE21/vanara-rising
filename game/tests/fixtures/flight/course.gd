extends RefCounted
## A bent course of the real length, with the sections of the real one.

const PARTS := {&"storm": Vector2(0.0, 0.25), &"light": Vector2(0.25, 0.45), &"mainaka": Vector2(0.45, 0.7),
	&"vision": Vector2(0.7, 0.9), &"shore": Vector2(0.9, 1.0)}

var _curve := Curve3D.new()


func _init() -> void:
	for p: Vector3 in [Vector3(486, 420, 700), Vector3(300, 380, 2600), Vector3(620, 430, 4800), Vector3(380, 360, 7000), Vector3(486, 300, 9000)]:
		_curve.add_point(p, Vector3(0, 0, -600), Vector3(0, 0, 600))


func length() -> float:
	return _curve.get_baked_length()


func point_at(distance: float) -> Vector3:
	return _curve.sample_baked(distance, true)


func frame_at(distance: float) -> Transform3D:
	var at := clampf(distance, 1.0, length() - 1.0)
	return Transform3D(Basis.looking_at(point_at(at + 1.0) - point_at(at - 1.0)), point_at(at))


func section_at(distance: float) -> StringName:
	for id: StringName in PARTS:
		if distance < PARTS[id].y * length():
			return id
	return &"shore"


func section_range(id: StringName) -> Vector2:
	return PARTS[id] * length()
