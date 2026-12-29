shader_type spatial;
render_mode cull_disabled, depth_draw_never, blend_mix, diffuse_lambert_wrap;
// Falling water: long streaks near the lip that tear into drops on the way down.
// UV is in water lengths, UV2 across and along one strand, COLOR.r how far down, COLOR.g front strands.

uniform sampler2D streaks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform float speed = 0.62;

void fragment() {
	// Water gathers speed as it falls: the picture is stretched the same way.
	float far = COLOR.r;
	float y = UV.y * mix(1.25, 0.8, far);
	float fall = TIME * speed;
	vec2 sway = (texture(streaks, vec2(UV.x * 0.4, y * 0.6 - fall * 0.4)).ba - 0.5) * 0.06;
	float a = texture(streaks, vec2(UV.x * 1.1, y * 0.9 - fall) + sway).r;
	float b = texture(streaks, vec2(UV.x * 2.7 + 0.37, y * 1.7 - fall * 1.45) + sway * 2.0).g;
	float fine = texture(streaks, vec2(UV.x * 6.1 + 0.71, y * 3.3 - fall * 2.1)).r;
	float broad = texture(streaks, vec2(UV.x * 0.35 + COLOR.b, y * 0.35 - fall * 0.35)).a;
	float water = a * 0.42 + b * 0.36 + fine * 0.22;
	float edge = 1.0 - abs(UV2.x * 2.0 - 1.0);
	edge = smoothstep(0.0, mix(0.35, 0.8, COLOR.g), edge + (broad - 0.5) * 0.3);
	float ends = smoothstep(0.0, 0.05, UV2.y) * mix(1.0, smoothstep(1.0, 0.7, UV2.y), COLOR.g);
	float torn = mix(0.24, 0.47, far) + (1.0 - edge) * 0.42 - (broad - 0.5) * 0.25;
	float body = smoothstep(torn, torn + 0.24, water);
	float solid = smoothstep(torn + 0.10, torn + 0.42, water);
	ALBEDO = mix(vec3(0.34, 0.45, 0.48), vec3(0.93, 0.96, 0.97), solid);
	float depth = texture(depth_map, SCREEN_UV).r;
	vec4 there = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float soft = smoothstep(0.0, 0.7, VERTEX.z - there.z / there.w);
	ALPHA = body * ends * soft * mix(0.80, 0.92, solid) * smoothstep(0.0, 0.25, edge);
	ROUGHNESS = 0.45;
	SPECULAR = 0.35;
	BACKLIGHT = vec3(0.45, 0.5, 0.52);
}
