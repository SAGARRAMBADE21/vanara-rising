extends "res://cinematics/effects/effect.gd"
## The one blade of grass between Sita and the guards. It bends in the air and does not break.

const HEIGHT := 0.21
const PARTS := 14
const BLADE := """
shader_type spatial;
render_mode cull_disabled;
uniform float bend = 0.0;
void vertex() {
	float up = UV.y * UV.y;
	VERTEX.x += up * (0.045 + bend);
	VERTEX.y -= up * abs(0.045 + bend) * 0.35;
}
void fragment() {
	float fold = abs(UV.x * 2.0 - 1.0);
	vec3 green = mix(vec3(0.10, 0.22, 0.05), vec3(0.42, 0.56, 0.16), UV.y);
	ALBEDO = mix(green * 1.25, green, smoothstep(0.0, 0.22, fold)) * (0.94 + 0.06 * sin(UV.x * 60.0));
	ROUGHNESS = 0.55;
	BACKLIGHT = green * 0.7;
}
"""

var _material: ShaderMaterial


func _begin() -> void:
	_material = _shaded(BLADE)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PARTS + 1:
		var up := float(i) / PARTS
		# Widest a little above the ground, folded along the middle.
		var half := 0.0045 * (1.0 - pow(up, 2.2)) * (0.75 + 0.25 * smoothstep(0.0, 0.25, up)) + 0.0002
		for j in 3:
			tool.set_uv(Vector2(j * 0.5, up))
			tool.set_normal(Vector3((j - 1) * 0.5, 0.0, 1.0).normalized())
			tool.add_vertex(Vector3((j - 1) * half, up * HEIGHT, 0.002 if j == 1 else 0.0))
	for i in PARTS:
		for j in 2:
			var a := i * 3 + j
			for corner: int in [a, a + 1, a + 3, a + 1, a + 4, a + 3]:
				tool.add_index(corner)
	_add(tool.commit(), _material)


func _show(_part: float) -> void:
	_material.set_shader_parameter("bend", 0.014 * sin(age * 0.9) + 0.006 * sin(age * 2.3 + 1.0))
