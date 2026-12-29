shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 colour : source_color = vec3(1.0, 0.78, 0.40);

varying flat float gone;

void vertex() {
	gone = INSTANCE_CUSTOM.x;
	VERTEX *= 1.0 + gone * 0.9;
}

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.5);
	float glint = 0.75 + 0.25 * sin(UV.x * 37.7 + TIME * 2.0);
	// Not yet lit far away, fully there from 700 m on.
	float shown = 1.0 - smoothstep(700.0, 1100.0, length(VERTEX));
	ALBEDO = colour * (0.8 + edge * 1.6) * glint;
	ALPHA = (1.0 - gone) * shown;
}
