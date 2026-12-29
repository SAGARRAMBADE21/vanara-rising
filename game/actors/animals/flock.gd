class_name Flock
extends Node3D
## Egrets or geese as one node and one MultiMesh. They stand around this node, take off when the player comes near, circle and land again.
## Put the node at the height of the water: no bird stands lower than that.
##
## For whoever draws the looks. The mesh has its feet at the origin and looks along -Z. For each bird the shader gets COLOR and
## INSTANCE_CUSTOM: x = 0 on the ground, 1 in the air, y = a random number from 0 to 1, z = when that began, on the clock of the
## uniform `now`, w = how fast it climbs in m/s (beat the wings when it climbs, glide when it sinks).

enum Bird { DOWN, UP, LANDING }

const STOP := 120.0
const GONE := 220.0
const STRIDE := 20  # floats of one bird in the buffer: 12 transform, 4 colour, 4 custom
const SLICES := 6  # each bird looks at the others every sixth frame
const CIRCLING := 14.0  # seconds in the air at least
const APART := 1.6
const FRIGHT := 25.0  # m/s with which the alarm runs through the birds
const STAND_IN := """
shader_type spatial;
uniform float now = 0.0;

void vertex() {
	float up = smoothstep(0.0, 0.4, now - INSTANCE_CUSTOM.z);
	up = INSTANCE_CUSTOM.x > 0.5 ? up : 1.0 - up;
	float beat = sin(now * 14.0 + INSTANCE_CUSTOM.y * 40.0) * smoothstep(-1.0, 1.0, INSTANCE_CUSTOM.w);
	VERTEX.y += up * beat * 0.12;
	VERTEX.x *= 1.0 + up * (1.2 + 0.4 * beat);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
}
"""

## `egret` or `goose`: a kind of animals.json that flies.
@export var kind: StringName = &"egret"
@export var count := 60
## They stand within this distance of the node.
@export var spread := 14.0
## What they circle over, from the node.
@export var circle_center := Vector3.ZERO
@export var circle_radius := 32.0
@export var mesh: Mesh
@export var shader: Shader

## func(x: float, z: float) -> float, for example WorldTerrain.height_at. Without it they stand as high as the node.
var height_at := Callable()
## Set further uniforms of `shader` here.
var material := ShaderMaterial.new()

var _birds: MultiMeshInstance3D
var _buffer := PackedFloat32Array()
var _now := 0.0
var _frame := 0
var _until := 0.0
var _speed := 8.0
var _altitude := 9.0
var _alarm := 14.0
var _flying := 0  # how many are not down
# Of each bird.
var _state := PackedByteArray()
var _at := PackedVector3Array()
var _velocity := PackedVector3Array()
var _push := PackedVector3Array()  # away from the ones too close
var _spot := PackedVector3Array()
var _leaves := PackedFloat32Array()  # when it takes off or turns down to land, 0 when it will not


func _ready() -> void:
	settle()


## All birds are on the ground, as after the start. Call it again after changing something.
func settle() -> void:
	clear()
	var data: Dictionary = Animal.kinds().get(String(kind), {})
	if count <= 0 or not data.has("fly"):
		if count > 0:
			push_warning("'%s' is no bird of animals.json" % kind)
		return
	_speed = data.run
	_altitude = data.fly
	_alarm = data.alarm
	_buffer.resize(count * STRIDE)
	for list: Variant in [_state, _at, _velocity, _push, _spot, _leaves]:
		list.resize(count)
	var tint := Color(data.tint)
	for i in count:
		var at := i * STRIDE
		var shade := tint.darkened(randf() * 0.15)
		_at[i] = _place(i)
		_velocity[i] = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		_buffer[at + 12] = shade.r
		_buffer[at + 13] = shade.g
		_buffer[at + 14] = shade.b
		_buffer[at + 15] = 1.0
		_buffer[at + 17] = randf()
		_buffer[at + 18] = -1.0
		_write(i)
	material.shader = shader if shader else _stand_in_shader()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh if mesh else _stand_in_mesh(data.height, data.length)
	many.instance_count = count
	many.buffer = _buffer
	_birds = MultiMeshInstance3D.new()
	_birds.multimesh = many
	_birds.material_override = material
	_birds.top_level = true
	# They move on drawn frames already.
	_birds.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_birds)


func clear() -> void:
	if _birds:
		_birds.free()
		_birds = null
	_flying = 0
	for list: Variant in [_buffer, _state, _at, _velocity, _push, _spot, _leaves]:
		list.clear()


## How many are in the air.
func flying() -> int:
	return _flying


func _process(delta: float) -> void:
	if not _birds:
		return
	var away := Animal.distance_to_view(self, global_position) - spread
	_birds.visible = away < GONE
	if away > STOP:
		if _flying:
			_down_at_once()
		return
	_now += delta
	material.set_shader_parameter(&"now", _now)
	_frame = (_frame + 1) % SLICES
	_watch()
	if _flying:
		_steer(delta)
		_birds.multimesh.buffer = _buffer


func _watch() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var here := player.global_position if player else Vector3.INF
	var gap := here.distance_to(global_position) if player else INF
	if gap < spread + _alarm:
		for i in range(_frame, _at.size(), SLICES):
			var calm := _state[i] == Bird.LANDING or _state[i] == Bird.DOWN and _leaves[i] == 0.0
			if calm and here.distance_to(_at[i]) < _alarm:
				_startle(here)
				return
	if _flying == _at.size() and _now > _until and gap > spread + _alarm * 1.5:
		_until = INF
		for i in _at.size():
			_spot[i] = _place(i)
			_leaves[i] = _now + randf() * 5.0


func _startle(from: Vector3) -> void:
	_until = _now + CIRCLING
	_flying = _at.size()
	for i in _at.size():
		if _state[i] != Bird.DOWN:
			_state[i] = Bird.UP
			_leaves[i] = 0.0
		elif _leaves[i] == 0.0:
			_leaves[i] = _now + from.distance_to(_at[i]) / FRIGHT + randf() * 0.3


func _steer(delta: float) -> void:
	var middle := Vector3.ZERO
	var drift := Vector3.ZERO
	var together := 0
	for i in _at.size():
		if _state[i] == Bird.UP:
			middle += _at[i]
			drift += _velocity[i]
			together += 1
	if together:
		middle /= together
		drift /= together
	var ring := global_position + circle_center
	var follow := 1.0 - exp(-1.8 * delta)
	var settling := 1.0 - exp(-3.0 * delta)
	for i in _at.size():
		var state := _state[i]
		if _leaves[i] > 0.0 and _now >= _leaves[i]:
			_leaves[i] = 0.0
			state = Bird.UP if state == Bird.DOWN else Bird.LANDING
			_state[i] = state
			if state == Bird.UP:
				_show(i, 1.0)
				_velocity[i] = (_velocity[i] * 1.5 + Vector3.UP * 3.0)
		if state == Bird.DOWN:
			continue
		var here := _at[i]
		var wish: Vector3
		if state == Bird.UP:
			if i % SLICES == _frame:
				_push[i] = _crowding(i, here)
			var luck := _buffer[i * STRIDE + 17]
			var out := here - ring
			out.y = 0.0
			var far := out.length()
			out = out / far if far > 0.1 else Vector3.RIGHT
			wish = Vector3(out.z, 0.0, -out.x) - out * clampf((far - circle_radius * (0.75 + 0.5 * luck)) * 0.12, -1.0, 1.0)
			wish = wish.normalized() * _speed + (drift - _velocity[i]) * 0.25 + (middle - here).limit_length(8.0) * 0.08 + _push[i]
			wish.y = clampf((ring.y + _altitude * (0.8 + 0.6 * luck) + sin(_now * 0.4 + luck * 9.0) - here.y) * 0.6, -2.0, 3.5)
			_velocity[i] = _velocity[i].lerp(wish, follow)
		else:
			var way := _spot[i] - here
			var left := way.length()
			if left < 0.25:
				_touch_down(i)
				continue
			# Slower and lower with every metre, so that it comes in on a slope and not from above.
			var flat := Vector2(way.x, way.z).length()
			way.y += minf(flat * 0.35, _altitude)
			wish = way.normalized() * clampf(left * 0.8, 1.0, _speed)
			_velocity[i] = _velocity[i].lerp(wish, settling)
		here += _velocity[i] * delta
		here.y = maxf(here.y, _spot[i].y if state == Bird.LANDING else global_position.y)
		_at[i] = here
		_write(i)


func _crowding(i: int, here: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for other in _at:
		if here.distance_squared_to(other) < APART * APART:
			push += here - other
	return push * 2.0


func _touch_down(i: int) -> void:
	_state[i] = Bird.DOWN
	_flying -= 1
	_at[i] = _spot[i]
	_velocity[i] = Vector3(_velocity[i].x, 0.0, _velocity[i].z).normalized()
	if _velocity[i] == Vector3.ZERO:
		_velocity[i] = Vector3.FORWARD
	_show(i, 0.0)
	_write(i)


## Nobody is near enough to see them come down.
func _down_at_once() -> void:
	for i in _at.size():
		_leaves[i] = 0.0
		if _state[i] != Bird.DOWN:
			_spot[i] = _place(i)
			_touch_down(i)
	_flying = 0
	_birds.multimesh.buffer = _buffer


## A place to stand: a sunflower keeps them apart, a little disorder hides its pattern.
func _place(i: int) -> Vector3:
	var out := Vector2.from_angle(i * 2.39996) * spread * sqrt((i + 0.5) / _at.size())
	out += Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4)) * spread / sqrt(_at.size())
	var at := global_position + Vector3(out.x, 0.0, out.y)
	if height_at.is_valid():
		at.y = maxf(at.y, height_at.call(at.x, at.z))
	return at


func _show(i: int, act: float) -> void:
	_buffer[i * STRIDE + 16] = act
	_buffer[i * STRIDE + 18] = _now


func _write(i: int) -> void:
	var at := i * STRIDE
	var here := _at[i]
	var velocity := _velocity[i]
	var flat := maxf(Vector2(velocity.x, velocity.z).length(), 0.001)
	var s := -velocity.x / flat
	var c := -velocity.z / flat
	_buffer[at] = c
	_buffer[at + 2] = s
	_buffer[at + 3] = here.x
	_buffer[at + 5] = 1.0
	_buffer[at + 7] = here.y
	_buffer[at + 8] = -s
	_buffer[at + 10] = c
	_buffer[at + 11] = here.z
	_buffer[at + 19] = velocity.y


static func _stand_in_shader() -> Shader:
	var made := Shader.new()
	made.code = STAND_IN
	return made


## A capsule that lies above the ground.
static func _stand_in_mesh(height: float, length: float) -> Mesh:
	var capsule := CapsuleMesh.new()
	capsule.height = length
	capsule.radius = length * 0.2
	capsule.radial_segments = 8
	capsule.rings = 2
	var arrays := capsule.get_mesh_arrays()
	for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		var points: PackedVector3Array = arrays[part]
		for i in points.size():
			points[i] = Vector3(points[i].x, points[i].z, -points[i].y)
			if part == Mesh.ARRAY_VERTEX:
				points[i].y += height * 0.6
		arrays[part] = points
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
