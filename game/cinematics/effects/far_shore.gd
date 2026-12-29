extends "res://cinematics/effects/effect.gd"
## The far shore at `at`, seen over the open sea from the side of -Z: water, three lines of wooded hills, mist and a few lights.
## The sea of the world ends long before this place.

const WATER := "res://world/shaders/water.gdshader"
const WAVES := "res://textures/water.webp"
const WIDTH := 5200.0
const HILL := """
shader_type spatial;
render_mode cull_disabled, specular_disabled, fog_disabled;
uniform vec3 wood : source_color;
uniform vec3 haze : source_color;
uniform float far = 0.5;
void fragment() {
	// UV.y is 1 along the ridge and 0 at the foot, where the sea mist lies.
	float leaves = 0.86 + 0.14 * sin(UV.x * 900.0 + sin(UV.y * 70.0) * 3.0) * sin(UV.y * 60.0 + UV.x * 310.0);
	ALBEDO = vec3(0.0);
	EMISSION = mix(wood * leaves * (0.75 + 0.35 * UV.y), haze, clamp(far + (1.0 - UV.y) * 0.45, 0.0, 1.0));
	ROUGHNESS = 1.0;
}
"""


func _begin() -> void:
	_sea()
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	var haze := Color(0.8, 0.74, 0.68)
	for line: Array in [[1300.0, 330.0, 0.72, Color(0.24, 0.36, 0.3), 3.1], [620.0, 190.0, 0.45, Color(0.16, 0.31, 0.19), 11.7], [0.0, 74.0, 0.2, Color(0.1, 0.24, 0.1), 23.9]]:
		var material := _shaded(HILL)
		material.set_shader_parameter("wood", line[3])
		material.set_shader_parameter("haze", haze)
		material.set_shader_parameter("far", line[2])
		_add(_ridge(line[1], line[4]), material).position.z = line[0]
	for i in _count(16):
		var bank := _glow(Color(haze, 0.0), 1.0)
		var look: StandardMaterial3D = bank.material_override
		look.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		look.albedo_color = Color(haze, 0.5)
		look.disable_fog = true
		bank.position = Vector3(dice.randf_range(-0.42, 0.42) * WIDTH, dice.randf_range(4.0, 26.0), dice.randf_range(-40.0, 560.0))
		bank.scale = Vector3(dice.randf_range(500.0, 1100.0), dice.randf_range(40.0, 90.0), 1.0)
	# The first lamps of a city that nobody has named yet.
	for i in 26:
		var lamp := _glow(Color(2.2, 1.35, 0.5), dice.randf_range(5.0, 10.0))
		(lamp.material_override as StandardMaterial3D).disable_fog = true
		lamp.position = Vector3(260.0 + dice.randfn(0.0, 130.0), dice.randf_range(26.0, 78.0), -20.0)


func _sea() -> void:
	var material: Material
	if ResourceLoader.exists(WATER) and ResourceLoader.exists(WAVES):
		material = ShaderMaterial.new()
		material.shader = load(WATER)
		# The values of WorldWater's sea.
		for pair: Array in [["waves", load(WAVES)], ["shallow", Color(0.05, 0.26, 0.30)], ["deep", Color(0.006, 0.035, 0.065)], ["swell", 0.75], ["wave_scale", 15.0], ["wave_strength", 0.8], ["clearness", 5.0], ["foam_width", 1.8]]:
			material.set_shader_parameter(pair[0], pair[1])
	else:
		material = StandardMaterial3D.new()
		material.albedo_color = Color(0.03, 0.12, 0.16)
		material.roughness = 0.2
	var near := PlaneMesh.new()
	near.size = Vector2(1500.0, 1200.0)
	near.subdivide_width = 220
	near.subdivide_depth = 170
	_add(near, material).position = Vector3(0.0, 0.0, -1200.0)
	var far := PlaneMesh.new()
	far.size = Vector2(9000.0, 8000.0)
	_add(far, material).position = Vector3(0.0, -1.2, -2400.0)


## A strip of land with the crowns of trees along its edge.
func _ridge(height: float, turn: float) -> Mesh:
	var hills := FastNoiseLite.new()
	hills.seed = int(turn * 10.0)
	hills.frequency = 0.0011
	hills.fractal_octaves = 4
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const PARTS := 1300
	for i in PARTS + 1:
		var x := (float(i) / PARTS - 0.5) * WIDTH
		var ends := 1.0 - smoothstep(0.36, 0.5, absf(x) / WIDTH)
		var crowns := absf(sin(x * 0.11 + turn)) * 3.0 + absf(sin(x * 0.27 + sin(x * 0.031) * 4.0)) * 3.5
		var top := (height * (0.55 + 0.75 * hills.get_noise_1d(x)) + crowns) * ends
		for up: float in [0.0, 1.0]:
			tool.set_uv(Vector2(float(i) / PARTS, up))
			tool.set_normal(Vector3.FORWARD)
			tool.add_vertex(Vector3(x, maxf(top, 1.0) if up > 0.0 else -4.0, 0.0))
	for i in PARTS:
		var a := i * 2
		for corner: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
			tool.add_index(corner)
	return tool.commit()
