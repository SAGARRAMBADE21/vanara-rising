class_name Crowd
extends Node3D
## Hundreds of vanaras that only stand, sit, cheer and run. One MultiMesh: no physics and no node for each figure.
## They face where this node faces (-Z), and after a run where they ran.
##
## For whoever draws the looks. The mesh has its feet at the origin and looks along -Z. For each figure the shader gets
## COLOR (fur) and INSTANCE_CUSTOM: x = action now + 4 * action before, y = a random number from 0 to 1,
## z = when the action begins, on the clock of the uniform `now`, w = cloth, 0 to 1. Actions: 0 stand, 1 sit, 2 cheer, 3 run.

enum Act { STAND, SIT, CHEER, RUN }

const STOP := 120.0
const GONE := 220.0
const STRIDE := 20  # floats of one figure in the buffer: 12 transform, 4 colour, 4 custom
const SLICES := 6  # each runner looks at the ground every sixth frame
const SLOWEST := 5.0
const FASTEST := 7.0
const LATEST := 0.7  # seconds until the last one follows
const SIZE_SPREAD := 0.08
## Size, fur and cloth of a kind. Every figure differs a little from it.
const LOOKS := {
	&"vanara_a": [1.0, Color(0.42, 0.29, 0.18), 0.05],
	&"vanara_b": [0.94, Color(0.56, 0.43, 0.27), 0.45],
	&"vanara_c": [1.05, Color(0.31, 0.22, 0.16), 0.8],
	&"bear": [1.15, Color(0.1, 0.085, 0.08), 0.6],
}
const STAND_IN := """
shader_type spatial;
uniform float now = 0.0;
varying float cloth;
varying float part;

// x: height above the ground, y: how tall, z: lean forward
vec3 pose(float act, float luck) {
	float t = now + luck * 7.0;
	if (act < 0.5) return vec3(0.0, 1.0 + 0.008 * sin(t * 1.7), 0.0);
	if (act < 1.5) return vec3(0.0, 0.58 + 0.005 * sin(t * 1.5), 0.0);
	if (act < 2.5) return vec3(0.32 * abs(sin(t * (4.0 + luck))), 1.02, 0.0);
	return vec3(0.1 * abs(sin(t * 9.0)), 0.96, 0.22);
}

void vertex() {
	float before = floor(INSTANCE_CUSTOM.x / 4.0);
	float act = INSTANCE_CUSTOM.x - before * 4.0;
	float turned = smoothstep(0.0, 0.35, now - INSTANCE_CUSTOM.z);
	vec3 p = mix(pose(before, INSTANCE_CUSTOM.y), pose(act, INSTANCE_CUSTOM.y), turned);
	part = VERTEX.y;
	cloth = INSTANCE_CUSTOM.w;
	VERTEX.y = VERTEX.y * p.y + p.x;
	VERTEX.z -= VERTEX.y * p.z;
}

void fragment() {
	vec3 dyed = mix(vec3(0.42, 0.1, 0.05), vec3(0.55, 0.4, 0.14), cloth);
	ALBEDO = part > 0.55 && part < 1.0 ? dyed : COLOR.rgb;
	ROUGHNESS = 0.95;
}
"""

@export var mesh: Mesh
@export var shader: Shader

## func(x: float, z: float) -> float, for example WorldTerrain.height_at. Without it the ground is flat, as high as the centre.
var height_at := Callable()
## Set further uniforms of `shader` here.
var material := ShaderMaterial.new()

var _figures: MultiMeshInstance3D
var _buffer := PackedFloat32Array()
var _center := Vector3.ZERO
var _from := Vector3.ZERO
var _radius := 0.0
var _now := 0.0
var _frame := 0
var _runners := PackedInt32Array()
# Of each figure.
var _yaw := PackedFloat32Array()
var _size := PackedFloat32Array()
var _goal := PackedVector2Array()
var _way := PackedVector2Array()  # velocity on the ground
var _climb := PackedFloat32Array()
var _start := PackedFloat32Array()
var _end := PackedFloat32Array()


func _init() -> void:
	add_to_group(&"hidden_in_cinematics")


## Puts `count` figures on a disc around `center`, in world space. Those of an earlier fill are gone.
func fill(center: Vector3, radius: float, count: int, kinds: Array) -> void:
	clear()
	if count <= 0:
		return
	_center = center
	_from = center
	_radius = radius
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(center)
	_buffer.resize(count * STRIDE)
	for list: Variant in [_yaw, _size, _goal, _way, _climb, _start, _end]:
		list.resize(count)
	# A sunflower keeps them apart, a little disorder hides its pattern.
	var gap := radius / sqrt(count)
	var facing := global_rotation.y if is_inside_tree() else rotation.y
	for i in count:
		var out := Vector2.from_angle(i * 2.39996) * radius * sqrt((i + 0.5) / count)
		out = (out + Vector2(luck.randf_range(-0.35, 0.35), luck.randf_range(-0.35, 0.35)) * gap).limit_length(radius)
		var look: Array = LOOKS.get(StringName(kinds[luck.randi() % kinds.size()]) if kinds else &"vanara_a", LOOKS[&"vanara_a"])
		var fur: Color = look[1]
		fur = fur.lightened(luck.randf() * 0.12) if luck.randf() < 0.5 else fur.darkened(luck.randf() * 0.25)
		_size[i] = look[0] * luck.randf_range(1.0 - SIZE_SPREAD, 1.0 + SIZE_SPREAD)
		_yaw[i] = facing + luck.randf_range(-0.45, 0.45)
		var at := i * STRIDE
		_buffer[at + 3] = center.x + out.x
		_buffer[at + 5] = _size[i]
		_buffer[at + 7] = _ground(center.x + out.x, center.z + out.y)
		_buffer[at + 11] = center.z + out.y
		_turn(i)
		_buffer[at + 12] = fur.r
		_buffer[at + 13] = fur.g
		_buffer[at + 14] = fur.b
		_buffer[at + 15] = 1.0
		_buffer[at + 17] = luck.randf()
		_buffer[at + 18] = -1.0
		_buffer[at + 19] = clampf(look[2] + luck.randf_range(-0.2, 0.2), 0.0, 1.0)
	material.shader = shader if shader else _stand_in_shader()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh if mesh else _stand_in_mesh()
	many.instance_count = count
	many.buffer = _buffer
	_figures = MultiMeshInstance3D.new()
	_figures.multimesh = many
	_figures.material_override = material
	_figures.top_level = true
	# They move on drawn frames already.
	_figures.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_figures)


func clear() -> void:
	if _figures:
		_figures.free()
		_figures = null
	for list: Variant in [_buffer, _runners, _yaw, _size, _goal, _way, _climb, _start, _end]:
		list.clear()


func stand() -> void:
	_all(Act.STAND)


func sit() -> void:
	_all(Act.SIT)


func cheer() -> void:
	_all(Act.CHEER)


## They run to `point`, keep their places around it and stand there.
func run_to(point: Vector3) -> void:
	var count := _yaw.size()
	var move := Vector2(point.x - _center.x, point.z - _center.z)
	_from = _center
	_center = point
	_runners.resize(count)
	for i in count:
		var at := i * STRIDE
		var here := Vector2(_buffer[at + 3], _buffer[at + 11])
		# Someone called away in the middle of a run still has the place he was running to.
		_goal[i] = (_goal[i] if _end[i] > 0.0 else here) + move
		var luck := _buffer[at + 17]
		var way := _goal[i] - here
		var speed := lerpf(SLOWEST, FASTEST, luck)
		var under_way := _end[i] > 0.0 and _now >= _start[i]
		_way[i] = way.normalized() * speed
		_start[i] = _now if under_way else _now + luck * LATEST
		_end[i] = maxf(_start[i] + way.length() / speed, 0.001)
		_runners[i] = i


func _process(delta: float) -> void:
	if not _figures:
		return
	var away := _distance() - _radius
	_figures.visible = away < GONE
	if away > STOP:
		if _runners:
			_arrive_at_once()
		return
	_now += delta
	material.set_shader_parameter(&"now", _now)
	if _runners:
		_run(delta)
		_figures.multimesh.buffer = _buffer


func _run(delta: float) -> void:
	_frame = (_frame + 1) % SLICES
	var ahead := delta * SLICES
	var turning := 1.0 - exp(-10.0 * delta)
	var done := false
	for i in _runners:
		if _now < _start[i]:
			continue
		var at := i * STRIDE
		var left := _end[i] - _now
		if left <= 0.0:
			_arrive(i)
			done = true
			continue
		var way := _way[i]
		var goal := _goal[i]
		var x := goal.x - way.x * left
		var z := goal.y - way.y * left
		var sets_off := int(_buffer[at + 16]) % 4 != Act.RUN
		if sets_off:
			_show(i, Act.RUN, _now)
		if sets_off or i % SLICES == _frame:
			_climb[i] = (_ground(x + way.x * ahead, z + way.y * ahead) - _buffer[at + 7]) / ahead
		_buffer[at + 3] = x
		_buffer[at + 7] += _climb[i] * delta
		_buffer[at + 11] = z
		if _now - _start[i] < 0.8:
			_yaw[i] = lerp_angle(_yaw[i], atan2(-way.x, -way.y), turning)
			_turn(i)
	if done:
		var still := PackedInt32Array()
		for i in _runners:
			if _end[i] > 0.0:
				still.append(i)
		_runners = still


func _arrive(i: int) -> void:
	var at := i * STRIDE
	_buffer[at + 3] = _goal[i].x
	_buffer[at + 7] = _ground(_goal[i].x, _goal[i].y)
	_buffer[at + 11] = _goal[i].y
	_end[i] = 0.0
	_show(i, Act.STAND, _now)


## Nobody is near enough to see them run.
func _arrive_at_once() -> void:
	for i in _runners:
		_yaw[i] = atan2(-_way[i].x, -_way[i].y)
		_turn(i)
		_arrive(i)
	_runners.clear()
	_figures.multimesh.buffer = _buffer


func _all(act: Act) -> void:
	if not _figures:
		return
	for i in _runners:
		_buffer[i * STRIDE + 7] = _ground(_buffer[i * STRIDE + 3], _buffer[i * STRIDE + 11])
		_end[i] = 0.0
	_runners.clear()
	for i in _yaw.size():
		_show(i, act, _now + _buffer[i * STRIDE + 17] * LATEST)
	_figures.multimesh.buffer = _buffer


func _show(i: int, act: Act, begin: float) -> void:
	var at := i * STRIDE + 16
	_buffer[at] = act + 4 * (int(_buffer[at]) % 4)
	_buffer[at + 2] = begin


func _turn(i: int) -> void:
	var at := i * STRIDE
	var c := cos(_yaw[i]) * _size[i]
	var s := sin(_yaw[i]) * _size[i]
	_buffer[at] = c
	_buffer[at + 2] = s
	_buffer[at + 8] = -s
	_buffer[at + 10] = c


func _ground(x: float, z: float) -> float:
	return height_at.call(x, z) if height_at.is_valid() else _center.y


func _distance() -> float:
	var eye: Node3D = get_viewport().get_camera_3d()
	if not eye:
		eye = get_tree().get_first_node_in_group(&"player") as Node3D
	if not eye:
		return 0.0
	var here := eye.global_position
	return minf(here.distance_to(_center), here.distance_to(_from)) if _runners else here.distance_to(_center)


static func _stand_in_shader() -> Shader:
	var made := Shader.new()
	made.code = STAND_IN
	return made


## A capsule of 1.8 m that stands on the ground.
static func _stand_in_mesh() -> Mesh:
	var capsule := CapsuleMesh.new()
	capsule.height = 1.8
	capsule.radius = 0.34
	capsule.radial_segments = 10
	capsule.rings = 3
	var arrays := capsule.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y += 0.9
	arrays[Mesh.ARRAY_VERTEX] = points
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
