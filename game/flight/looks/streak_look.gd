extends MultiMeshInstance3D
## Air rushing past the camera. Not with `reduced_motion`.

const COUNT := 90

var _material := ShaderMaterial.new()


func _init() -> void:
	_material.shader = load("res://flight/looks/streaks.gdshader")
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.025, 4.5)
	quad.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = COUNT
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-20, -20, -80), Vector3(40, 40, 100))
	var random := RandomNumberGenerator.new()
	random.seed = 2
	for i in COUNT:
		var turn := random.randf() * TAU
		var out := random.randf_range(4.0, 15.0)
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, turn), Vector3(cos(turn), sin(turn), 0.0) * out))
		multimesh.set_instance_custom_data(i, Color(random.randf(), 0, 0, 0))


func rush(travelled: float, hurry: float) -> void:
	visible = not Settings.get_value("reduced_motion")
	_material.set_shader_parameter("travelled", fposmod(travelled, 80.0))
	_material.set_shader_parameter("strength", 0.08 + 0.4 * clampf(hurry, 0.0, 1.0))
