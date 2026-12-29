extends MultiMeshInstance3D
## All rings in one draw call. A ring that was flown through opens and fades.

const FADE := 0.7

var _fading: Dictionary[int, float] = {}


func build(places: Array[Transform3D], radius: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.22
	torus.outer_radius = radius + 0.22
	torus.rings = 72
	torus.ring_segments = 8
	var material := ShaderMaterial.new()
	material.shader = load("res://flight/looks/ring.gdshader")
	torus.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = torus
	multimesh.instance_count = places.size()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in places.size():
		# The torus lies flat, the ring stands across the way.
		multimesh.set_instance_transform(i, places[i] * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
		multimesh.set_instance_custom_data(i, Color(0, 0, 0, 0))


func take(index: int) -> void:
	_fading[index] = 0.0


func _process(delta: float) -> void:
	for index: int in _fading.keys():
		_fading[index] = minf(_fading[index] + delta / FADE, 1.0)
		multimesh.set_instance_custom_data(index, Color(_fading[index], 0, 0, 0))
		if _fading[index] == 1.0:
			_fading.erase(index)
