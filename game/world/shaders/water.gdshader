shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D waves : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 shallow : source_color = vec3(0.10, 0.28, 0.27);
uniform vec3 deep : source_color = vec3(0.012, 0.055, 0.075);
uniform float clearness = 3.4;      // metres you can see down
uniform float wave_scale = 7.0;
uniform float wave_strength = 0.55;
uniform float swell = 0.0;          // height of sea waves
uniform float foam_width = 0.55;
uniform bool flows = false;         // UV.y runs downstream
uniform float speed = 1.0;
global uniform float world_storm;

varying vec3 at;

float sea(vec2 p, float t) {
	return sin(p.x * 0.045 + t * 0.9) * 0.45 + sin(p.y * 0.07 - t * 1.15 + p.x * 0.02) * 0.38 + sin((p.x + p.y) * 0.13 + t * 1.7) * 0.17;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (swell > 0.0) {
		float h = swell * (1.0 + world_storm * 1.8);
		VERTEX.y += sea(at.xz, TIME) * h;
		float e = 1.5;
		NORMAL = normalize(vec3((sea(at.xz - vec2(e, 0.0), TIME) - sea(at.xz + vec2(e, 0.0), TIME)) * h, 2.0 * e, (sea(at.xz - vec2(0.0, e), TIME) - sea(at.xz + vec2(0.0, e), TIME)) * h));
	}
}

void fragment() {
	vec2 uv = flows ? vec2(UV.x * 1.0, UV.y) : at.xz / wave_scale;
	vec2 run = flows ? vec2(0.0, -1.0) : vec2(0.35, 0.22);
	float t = TIME * 0.09 * speed;
	vec4 a = texture(waves, uv + run * t);
	vec4 b = texture(waves, uv * 1.73 + run * t * 1.4 + vec2(0.31, 0.07));
	vec4 c = texture(waves, at.xz / 41.0 + vec2(t * 0.12, 0.0));
	vec2 n = ((a.rg + b.rg) - 1.0) * wave_strength * (0.6 + c.a * 0.8) * (1.0 + world_storm * 0.6);
	float away = length(VERTEX);
	n *= mix(1.0, 0.35, smoothstep(40.0, 300.0, away));
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL * (FRONT_FACING ? 1.0 : -1.0), 0.0)).xyz + vec3(n.x, 0.0, n.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float raw = texture(depth_map, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float through = max(-behind.z / behind.w * -1.0 * -1.0 + VERTEX.z, 0.0);
	vec2 bent = SCREEN_UV + n * 0.035 * clamp(through, 0.0, 1.0);
	float raw2 = texture(depth_map, bent).r;
	vec4 behind2 = INV_PROJECTION_MATRIX * vec4(bent * 2.0 - 1.0, raw2, 1.0);
	float through2 = -behind2.z / behind2.w + VERTEX.z;
	if (through2 < 0.0) { bent = SCREEN_UV; through2 = through; }
	float murk = 1.0 - exp(-through2 / clearness);
	vec3 below = textureLod(screen, bent, 0.0).rgb;
	vec3 body = mix(shallow, deep, clamp(through2 / (clearness * 2.2), 0.0, 1.0));
	float edge = 1.0 - smoothstep(0.0, foam_width, through);
	float foam = smoothstep(0.35, 0.8, edge * 0.8 + a.b * b.b * 2.4 * edge + (flows ? a.b * 0.3 : 0.0));
	if (flows) { foam = max(foam, smoothstep(0.5, 0.95, COLOR.r + a.b * b.a - 0.25)); }
	if (swell > 0.0) { foam = max(foam, smoothstep(0.62, 0.95, sea(at.xz, TIME) * 0.5 + 0.5 + a.b * 0.25) * a.b * (0.4 + world_storm)); }
	ALBEDO = mix(body, vec3(0.86, 0.92, 0.94), foam);
	EMISSION = below * (1.0 - murk) * (1.0 - foam) * mix(vec3(1.0), shallow * 2.6, clamp(through2 / clearness, 0.0, 1.0));
	ALBEDO *= mix(murk, 1.0, foam);
	ROUGHNESS = mix(0.06, 0.6, foam);
	SPECULAR = 0.55;
	METALLIC = 0.0;
}
