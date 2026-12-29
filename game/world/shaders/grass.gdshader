shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Blades around the eye. The node moves in whole steps of the grid, so each blade keeps its place in the world.

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D normal_map : filter_linear, repeat_disable;
uniform sampler2D ground_map : filter_linear, repeat_disable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float half_size = 1024.0;
uniform float cell = 0.5;
uniform float from = 0.0;
uniform float to = 26.0;
uniform float width_more = 1.0;
global uniform vec3 world_eye;
global uniform vec3 world_player;
global uniform float world_wind;
global uniform float world_wetness;
global uniform float world_snowfall;

varying vec3 tone;
varying float along;

vec4 hash4(vec2 p) {
	vec4 q = fract(vec4(p.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

float land(vec2 p) {
	vec2 g = clamp(p + half_size, vec2(0.0), vec2(half_size * 2.0 - 1.0));
	ivec2 i = ivec2(g);
	vec2 f = g - vec2(i);
	return mix(mix(texelFetch(height_map, i, 0).r, texelFetch(height_map, i + ivec2(1, 0), 0).r, f.x), mix(texelFetch(height_map, i + ivec2(0, 1), 0).r, texelFetch(height_map, i + ivec2(1, 1), 0).r, f.x), f.y);
}

void vertex() {
	vec2 corner = MODEL_MATRIX[3].xz;
	vec2 id = floor(corner / cell + 0.5);
	vec4 h = hash4(id);
	vec4 h2 = hash4(id + 71.3);
	vec2 root = corner + (h.xy - 0.5) * cell * 1.5;
	vec2 uv = (root + half_size) / (half_size * 2.0);
	vec4 g = textureLod(ground_map, uv, 0.0);
	vec2 bn = textureLod(normal_map, uv, 0.0).xy * 2.0 - 1.0;
	float up = sqrt(max(1.0 - dot(bn, bn), 0.0));
	float macro = textureLod(noise_map, root / 210.0, 0.0).r;
	vec4 patches = textureLod(noise_map, root / 23.0, 0.0);
	float grows = (1.0 - smoothstep(0.12, 0.62, g.r + (textureLod(noise_map, root / 7.3, 0.0).r - 0.5) * 3.0 * g.r * (1.0 - g.r))) * (1.0 - smoothstep(0.12, 0.45, g.b)) * (1.0 - smoothstep(0.05, 0.4, g.a)) * smoothstep(0.80, 0.90, up);
	grows *= mix(1.0, 0.16 + 0.55 * smoothstep(0.52, 0.72, patches.r), smoothstep(0.25, 0.75, g.g)) * (0.55 + 0.75 * smoothstep(0.25, 0.6, patches.b));
	float d = distance(root, world_eye.xz);
	float ring = smoothstep(from - 3.0, from + 1.0, d) * (1.0 - smoothstep(to * 0.72, to, d));
	along = UV.y;
	if (from <= 0.0) { ring = 1.0 - smoothstep(to * 0.72, to, d); }
	if (h.z > grows * ring) {
		VERTEX = vec3(0.0);
	} else {
		float size = (0.55 + 0.75 * h2.x) * mix(0.75, 1.35, smoothstep(0.3, 0.7, patches.g)) * mix(0.7, 1.0, smoothstep(0.0, 0.35, grows));
		float turn = h.w * 6.2832;
		mat2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		vec3 v = VERTEX * vec3(size * width_more, size, size * width_more);
		v.xz = r * v.xz;
		vec3 w = vec3(root.x + v.x, 0.0, root.y + v.z);
		w.y = land(w.xz - v.xz * 0.35) + v.y - 0.02;
		// Wind runs over the field in waves.
		vec2 way = normalize(vec2(0.8, 0.55));
		float gust = textureLod(noise_map, root / 38.0 - way * TIME * 0.11 * (0.4 + world_wind), 0.0).r;
		float lean = along * along * size * (0.05 + world_wind * (0.10 + 0.75 * smoothstep(0.42, 0.75, gust)));
		w.xz += way * lean + vec2(sin(TIME * 3.1 + root.x * 2.3 + h.x * 6.0), cos(TIME * 2.7 + root.y * 2.1)) * 0.018 * along * (0.5 + world_wind);
		w.y -= lean * lean * 0.6;
		vec2 off = w.xz - world_player.xz;
		float push = (1.0 - smoothstep(0.25, 1.0, length(off))) * step(abs(w.y - world_player.y), 1.4) * along;
		w.xz += normalize(off + 0.001) * push * 0.42;
		w.y -= push * 0.22 * size;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
		vec3 face = vec3(r * NORMAL.xz, NORMAL.y).xzy;
		NORMAL = normalize(mix(vec3(bn.x, up, bn.y), face, 0.30));
		vec3 low = vec3(0.030, 0.056, 0.012);
		vec3 high = mix(vec3(0.105, 0.185, 0.034), vec3(0.185, 0.215, 0.050), h2.y * 0.7);
		high = mix(high, vec3(0.40, 0.31, 0.13), step(0.90, h2.z) * 0.8 + 0.25 * smoothstep(0.6, 0.8, patches.a));
		tone = mix(low, high, pow(along, 0.8)) * mix(vec3(0.82, 0.86, 0.7), vec3(1.12, 1.06, 0.92), macro) * (0.78 + 0.4 * macro);
		tone = mix(tone, vec3(0.86, 0.90, 0.97), world_snowfall * along);
	}
}

void fragment() {
	ALBEDO = tone * mix(1.0, 0.72, world_wetness);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = mix(0.62, 0.30, world_wetness);
	SPECULAR = 0.10 * along;
	AO = mix(0.35, 1.0, along);
	AO_LIGHT_AFFECT = 0.5;
	BACKLIGHT = tone * vec3(1.0, 1.15, 0.5) * 0.9 * along;
}
