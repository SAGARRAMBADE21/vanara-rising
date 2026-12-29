extends Node3D
## Stand-in: his shadow, dark and too large, on the clouds below him, and strands of it that reach up.

const STRANDS := 7
const RINGS := 16
const SIDES := 8

var _shadow := MeshInstance3D.new()
var _strands := MeshInstance3D.new()
var _dark := StandardMaterial3D.new()


func build() -> void:
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_texture = Mist.texture()
	shade.albedo_color = Color(0.02, 0.02, 0.05)
	var plane := PlaneMesh.new()
	plane.size = Vector2(46.0, 34.0)
	plane.material = shade
	_shadow.name = "Shadow"
	_shadow.mesh = plane
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dark.albedo_color = Color(0.02, 0.02, 0.05, 0.0)
	_strands.name = "Strands"
	_strands.mesh = _mesh()
	_strands.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strands)


## 0 is nothing, 1 is up to his feet. The shadow lies `below` metres under him.
func reach(amount: float, below: float) -> void:
	_shadow.position.y = -below
	_strands.position.y = -below
	_strands.scale.y = maxf(amount, 0.01) * below
	_dark.albedo_color.a = amount * 0.85


## Strands one metre high, stretched later, from a wide foot that bend together at his feet.
func _mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in STRANDS:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * strand / STRANDS + sin(strand * 5.0) * 0.3)
		var first := strand * (RINGS + 1) * SIDES
		for ring in RINGS + 1:
			var up := float(ring) / RINGS
			var bend := out.rotated(Vector3.UP, up * 1.2) * lerpf(9.0 + sin(strand * 3.0) * 3.0, 0.5, pow(up, 0.6))
			var middle := bend + Vector3.UP * up
			for side in SIDES:
				var angle := TAU * side / SIDES
				tool.add_vertex(middle + Vector3(cos(angle), 0.0, sin(angle)) * lerpf(1.3, 0.12, up))
		for ring in RINGS:
			for side in SIDES:
				var a := first + ring * SIDES + side
				var b := first + ring * SIDES + (side + 1) % SIDES
				for corner: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
					tool.add_index(corner)
	tool.generate_normals()
	tool.set_material(_dark)
	return tool.commit()
