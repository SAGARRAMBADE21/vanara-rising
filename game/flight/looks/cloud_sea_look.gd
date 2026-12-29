extends Node3D
## A fine plane around him and a coarse one out to the horizon.

const CELL := 16.0
const NEAR := 2400.0
const FAR := 14000.0

var _material := ShaderMaterial.new()


func build(coarse: bool) -> void:
	_material.shader = load("res://flight/looks/cloud_sea.gdshader")
	_plane(NEAR, int(NEAR / CELL) / (2 if coarse else 1) - 1, 0.0)
	# Lower than the deepest fold, so that it never shows through.
	_plane(FAR, 40, -14.0)


func set_dark(amount: float) -> void:
	_material.set_shader_parameter("dark", amount)


func _plane(size: float, cuts: int, height: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * size
	mesh.subdivide_width = cuts
	mesh.subdivide_depth = cuts
	mesh.material = _material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position.y = height
	node.custom_aabb = AABB(Vector3(-size, -40.0, -size) * 0.5, Vector3(size, 80.0, size))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
