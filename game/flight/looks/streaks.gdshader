shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float travelled = 0.0;
uniform float strength = 0.0;

const float DEPTH = 80.0;

void vertex() {
	// INSTANCE_CUSTOM.x is where on its line a streak begins.
	VERTEX.z += 12.0 - DEPTH * (1.0 - fract(travelled / DEPTH + INSTANCE_CUSTOM.x));
}

void fragment() {
	float along = UV.y * (1.0 - UV.y) * 4.0;
	ALBEDO = vec3(0.85, 0.92, 1.0);
	ALPHA = along * strength * smoothstep(2.0, 12.0, -VERTEX.z) * (1.0 - smoothstep(45.0, 68.0, -VERTEX.z));
}
