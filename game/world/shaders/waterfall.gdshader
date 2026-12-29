shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D streaks : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.82, 0.92, 0.97, 1.0);
uniform float speed = 0.55;
uniform float tall = 40.0;
uniform float wide = 10.0;

void vertex() {
	float w = textureLod(streaks, vec2(UV.x * 1.3, UV.y * 0.4 - TIME * speed * 0.35), 0.0).b - 0.5;
	VERTEX += NORMAL * w * 1.4 * smoothstep(0.0, 0.25, UV.y);
}

void fragment() {
	vec2 size = vec2(wide / 9.0, tall / 26.0);
	float fall = TIME * speed;
	float a = texture(streaks, UV * size + vec2(0.0, -fall)).r;
	float b = texture(streaks, UV * size * vec2(1.9, 1.3) + vec2(0.37, -fall * 1.55)).g;
	float broad = texture(streaks, vec2(UV.x * size.x * 0.5, UV.y * 0.3 - fall * 0.2)).a;
	float edge = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float body = a * 0.6 + b * 0.55 + broad * 0.35 - 0.42;
	float thick = smoothstep(0.05, 0.6, body + edge * 0.35 - 0.12);
	ALBEDO = tint.rgb * mix(0.62, 1.1, smoothstep(0.1, 0.8, body));
	ALPHA = clamp(thick * edge * smoothstep(0.0, 0.03, UV.y), 0.0, 1.0) * 0.94;
	ROUGHNESS = 0.55;
	BACKLIGHT = vec3(0.35);
	SPECULAR = 0.3;
}
