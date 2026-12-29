shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

void vertex() {
	// COLOR.r is how far out on the wing a point lies.
	float beat = sin(TIME * 9.0 + float(INSTANCE_ID) * 1.9);
	float outer = sin(TIME * 9.0 + float(INSTANCE_ID) * 1.9 - 0.9);
	float out = COLOR.r;
	VERTEX.y += out * (beat * 0.42 + outer * out * 0.30);
	VERTEX.x *= 1.0 - out * out * 0.12 * abs(beat);
}

void fragment() {
	ALBEDO = COLOR.g > 0.5 ? vec3(0.10, 0.09, 0.09) : vec3(0.88, 0.85, 0.80);
	ROUGHNESS = 0.9;
}
