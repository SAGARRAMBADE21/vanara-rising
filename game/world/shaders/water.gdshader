shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D waves : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 shallow : source_color = vec3(0.10, 0.28, 0.27);
uniform vec3 deep : source_color = vec3(0.012, 0.055, 0.075);
uniform float clearness = 3.4;      // metres you can see down
uniform float wave_scale = 7.0;
uniform float wave_strength = 0.2;
uniform float swell = 0.0;          // height of sea waves
uniform float foam_width = 0.55;
uniform bool flows = false;         // UV.y runs downstream
uniform float speed = 1.0;
uniform float shore_low = 0.22;     // how high the shore stands against the sky, 0 = open sea
uniform vec3 shore_tone : source_color = vec3(0.10, 0.12, 0.10);
global uniform float world_storm;
global uniform float world_wind;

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

vec3 view_at(vec2 uv, mat4 back) {
	vec4 p = back * vec4(uv * 2.0 - 1.0, texture(depth_map, uv).r, 1.0);
	return p.xyz / p.w;
}

void fragment() {
	vec2 uv = flows ? UV : at.xz / wave_scale;
	vec2 run = flows ? vec2(0.0, -1.0) : vec2(0.35, 0.22);
	float t = TIME * 0.09 * speed;
	float away = length(VERTEX);
	vec4 a = texture(waves, uv + run * t);
	vec4 b = texture(waves, uv * 1.73 + run * t * 1.4 + vec2(0.31, 0.07));
	vec4 c = texture(waves, at.xz / 41.0 + vec2(t * 0.12, 0.0));
	vec4 broad = texture(waves, uv * 0.17 + run * t * 0.3);
	// Calm sheets and ruffled patches, as wind leaves them.
	float ruffle = mix(0.25, 1.25, smoothstep(0.35, 0.7, c.a)) * (0.6 + world_wind * 0.6);
	vec2 n = ((a.rg + b.rg - 1.0) * ruffle + (broad.rg - 0.5) * 0.8) * wave_strength * (1.0 + world_storm * 2.0);
	n *= mix(1.0, 0.22, smoothstep(15.0, 220.0, away));
	vec3 flat_n = (INV_VIEW_MATRIX * vec4(NORMAL * (FRONT_FACING ? 1.0 : -1.0), 0.0)).xyz;
	vec3 wn = normalize(flat_n + vec3(n.x, 0.0, n.y));
	vec3 vn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	NORMAL = vn;

	float through = max(VERTEX.z - view_at(SCREEN_UV, INV_PROJECTION_MATRIX).z, 0.0);
	vec2 bent = SCREEN_UV + n * 0.10 * clamp(through, 0.0, 1.0) / max(away * 0.12, 1.0);
	float through2 = VERTEX.z - view_at(bent, INV_PROJECTION_MATRIX).z;
	if (through2 < 0.0) { bent = SCREEN_UV; through2 = through; }
	// The way of light through the water, not only the way down.
	vec3 lost = exp(-through2 / (clearness * vec3(0.55, 1.25, 1.15)));
	vec3 below = textureLod(screen, bent, 0.0).rgb * lost;
	vec3 body = mix(shallow, deep, clamp(through2 / (clearness * 2.0), 0.0, 1.0));
	float murk = 1.0 - (lost.r + lost.g + lost.b) / 3.0;

	float edge = 1.0 - smoothstep(0.0, foam_width, through);
	float bubbles = a.b * 0.6 + b.b * 0.6;
	float foam = smoothstep(0.55, 0.95, edge * 0.55 + bubbles * edge);
	if (flows) { foam = max(foam, smoothstep(0.55, 1.0, COLOR.r + bubbles * 0.7 - 0.45)); }
	if (swell > 0.0) { foam = max(foam, smoothstep(0.62, 0.95, sea(at.xz, TIME) * 0.5 + 0.5 + a.b * 0.25) * a.b * (0.4 + world_storm)); }

	// Reflection: follow the mirrored ray over the picture; where it finds nothing, the sky answers.
	float facing = clamp(dot(vn, VIEW), 0.0, 1.0);
	float mirror = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	vec3 ray = reflect(-VIEW, normalize(mix((VIEW_MATRIX * vec4(flat_n, 0.0)).xyz, vn, 0.45)));
	vec3 found = vec3(0.0);
	float hit = 0.0;
	float reach = 0.6 + away * 0.02;
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float total = reach * dither;
	for (int i = 0; i < 28; i++) {
		total += reach;
		vec3 p = VERTEX + ray * total;
		vec4 q = PROJECTION_MATRIX * vec4(p, 1.0);
		vec2 s = q.xy / q.w * 0.5 + 0.5;
		if (q.w <= 0.0 || s.x < 0.0 || s.x > 1.0 || s.y < 0.0 || s.y > 1.0) { break; }
		float behind = view_at(s, INV_PROJECTION_MATRIX).z - p.z;
		if (behind > 0.0 && behind < reach * 2.5 + 1.0) {
			vec2 rim = smoothstep(vec2(0.0), vec2(0.14), s) * (1.0 - smoothstep(vec2(0.86), vec2(1.0), s));
			hit = rim.x * rim.y;
			found = textureLod(screen, s, 0.0).rgb;
			break;
		}
		reach *= 1.22;
	}
	mirror *= 1.0 - foam;
	float rise = normalize((INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz).y;
	float shore = (1.0 - smoothstep(shore_low, shore_low + 0.16, rise)) * step(0.01, shore_low) * (1.0 - hit);
	found = mix(shore_tone, found, hit);
	hit = max(hit, shore);
	ALBEDO = mix(body * murk, vec3(0.80, 0.86, 0.88), foam);
	EMISSION = below * (1.0 - foam) * (1.0 - mirror) + found * hit * mirror;
	ROUGHNESS = mix(0.05 + 0.10 * smoothstep(30.0, 400.0, away), 0.7, foam);
	SPECULAR = 0.5 * (1.0 - hit * smoothstep(0.0, 0.3, mirror));
	METALLIC = 0.0;
}
