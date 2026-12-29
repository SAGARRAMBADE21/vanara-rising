shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 colour : source_color = vec3(0.85, 0.93, 1.0);

varying flat float phase;

void vertex() {
	phase = COLOR.r;
}

void fragment() {
	// UV.x runs along the ribbon, a pulse travels down it.
	float run = fract(UV.x * 1.5 - TIME * 0.55 + phase);
	float pulse = smoothstep(0.0, 0.12, run) * (1.0 - smoothstep(0.12, 0.75, run));
	float across = 1.0 - pow(abs(UV.y * 2.0 - 1.0), 2.0);
	float ends = smoothstep(0.0, 0.08, UV.x) * (1.0 - smoothstep(0.92, 1.0, UV.x));
	float distant = length(VERTEX);
	ALBEDO = colour;
	ALPHA = pulse * across * ends * 0.42 * smoothstep(3.0, 14.0, distant) * (1.0 - smoothstep(500.0, 800.0, distant));
}
