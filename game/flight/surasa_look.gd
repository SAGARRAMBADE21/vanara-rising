extends Node3D
## Stand-in: the open maw of a great serpent, seen as a dark shape with teeth and a
## faint warm throat, on a neck that goes down into the clouds. No face.

const SIDES := 48
const TEETH := 18

var _head := MeshInstance3D.new()
var _teeth := MultiMeshInstance3D.new()
var _outer: float
var _length: float
var _skin := StandardMaterial3D.new()
var _radius := -1.0


func build(outer: float, length: float, depth: float) -> void:
	_outer = outer
	_length = length
	_skin.albedo_color = Color(0.09, 0.13, 0.12)
	_skin.roughness = 0.55
	_head.name = "Head"
	_head.mesh = _tube([Vector2(0.86, 0.0), Vector2(1.0, -3.0), Vector2(0.98, -9.0), Vector2(0.8, -length)])
	add_child(_head)
	var neck := MeshInstance3D.new()
	neck.name = "Neck"
	neck.mesh = _neck(depth)
	add_child(neck)
	var fang := CylinderMesh.new()
	fang.top_radius = 0.0
	fang.bottom_radius = 0.75
	fang.height = 4.5
	fang.radial_segments = 10
	var bone := StandardMaterial3D.new()
	bone.albedo_color = Color(0.78, 0.72, 0.58)
	bone.roughness = 0.6
	fang.material = bone
	_teeth.name = "Teeth"
	_teeth.multimesh = MultiMesh.new()
	_teeth.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_teeth.multimesh.mesh = fang
	_teeth.multimesh.instance_count = TEETH
	add_child(_teeth)
	var throat := OmniLight3D.new()
	throat.name = "Throat"
	throat.light_color = Color(1.0, 0.5, 0.25)
	throat.light_energy = 3.0
	throat.omni_range = outer * 1.4
	throat.position.z = -length * 0.6
	add_child(throat)
	open(4.0)


## The free radius of the mouth. The lips close by narrowing the whole head a little.
func open(radius: float) -> void:
	if is_equal_approx(radius, _radius):
		return
	_radius = radius
	var wide := remap(radius, 4.0, 13.0, 0.55, 1.0)
	_head.scale = Vector3(wide, wide, 1.0)
	for i in TEETH:
		var angle := TAU * (i + 0.5) / TEETH
		var out := Vector3(cos(angle), sin(angle), 0.0)
		# Rooted in the lips, pointing inward and back; the longest above and below.
		var size := lerpf(0.55, 1.0, absf(sin(angle)))
		var tip := (-out + Vector3.FORWARD * 0.9).normalized()
		var turn := Basis(Quaternion(Vector3.UP, tip)).scaled(Vector3.ONE * size)
		_teeth.multimesh.set_instance_transform(i, Transform3D(turn, out * (_outer * 0.86 * wide) + tip * size * 1.8))


## A thick ring along Z, open at both ends: the outer side, then back along the inner side.
func _tube(outline: Array[Vector2]) -> ArrayMesh:
	var line: Array[Vector2] = []
	for p in outline:
		line.append(Vector2(p.x * _outer, p.y))
	for i in range(outline.size() - 1, -1, -1):
		line.append(Vector2(outline[i].x * _outer * 0.86, outline[i].y))
	line.append(line[0])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in line:
		for side in SIDES:
			var angle := TAU * side / SIDES
			tool.add_vertex(Vector3(cos(angle) * p.x, sin(angle) * p.x, p.y))
	return _finish(tool, line.size(), [0, 1, 2, 1, 3, 2])


## From under the back of the head down and away, thicker towards the foot.
func _neck(depth: float) -> ArrayMesh:
	const RINGS := 24
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS + 1:
		var part := float(ring) / RINGS
		var middle := Vector3(sin(part * 5.0) * 14.0 * part, -_outer * 0.8 - depth * part, -_length * 0.6 - sin(part * 3.0) * 30.0)
		var thick := lerpf(_outer * 0.45, _outer * 0.9, part)
		for side in SIDES:
			var angle := TAU * side / SIDES
			tool.add_vertex(middle + Vector3(cos(angle), 0.0, sin(angle)) * thick)
	return _finish(tool, RINGS + 1, [0, 2, 1, 1, 2, 3])


## `order` is the way round the four corners a, b and the two of the next ring, so that the faces look outwards.
func _finish(tool: SurfaceTool, rings: int, order: Array[int]) -> ArrayMesh:
	for ring in rings - 1:
		for side in SIDES:
			var a := ring * SIDES + side
			var b := ring * SIDES + (side + 1) % SIDES
			for corner in order:
				tool.add_index([a, b, a + SIDES, b + SIDES][corner])
	tool.generate_normals()
	tool.set_material(_skin)
	return tool.commit()
