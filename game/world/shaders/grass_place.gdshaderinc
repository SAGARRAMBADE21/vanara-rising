// Where grass stands, how high and how thick. Shared by the blades and the weeds between them.
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D normal_map : filter_linear, repeat_disable;
uniform sampler2D ground_map : filter_linear, repeat_disable;     // trail, woods, beach, snow
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D pictures : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float half_size = 1024.0;
uniform float cell = 0.5;
uniform float from = 0.0;
uniform float to = 26.0;
global uniform vec3 world_eye;
global uniform vec3 world_player;
global uniform float world_wind;
global uniform float world_wetness;
global uniform float world_snowfall;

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

struct Spot {
	float grows;    // 0 to 1: how thick
	float high;     // how high, 1 = common
	float woods;
	vec4 patches;
	vec3 up;
};

Spot spot_at(vec2 root) {
	Spot o;
	vec2 uv = (root + half_size) / (half_size * 2.0);
	vec4 g = textureLod(ground_map, uv, 0.0);
	vec2 bn = textureLod(normal_map, uv, 0.0).xy * 2.0 - 1.0;
	o.up = vec3(bn.x, sqrt(max(1.0 - dot(bn, bn), 0.0)), bn.y);
	o.patches = textureLod(noise_map, root / 23.0, 0.0);
	vec4 small = textureLod(noise_map, root / 6.1, 0.0);
	float trail = g.r + (small.r - 0.5) * 2.6 * g.r * (1.0 - g.r);
	o.grows = (1.0 - smoothstep(0.10, 0.58, trail)) * (1.0 - smoothstep(0.12, 0.45, g.b)) * (1.0 - smoothstep(0.05, 0.4, g.a)) * smoothstep(0.76, 0.90, o.up.y);
	o.woods = smoothstep(0.25, 0.75, g.g);
	// Under trees it stays in light patches, outside it only thins out here and there.
	o.grows *= mix(0.45 + 0.75 * smoothstep(0.30, 0.55, small.b * 0.5 + o.patches.b * 0.5), 0.10 + 0.95 * smoothstep(0.50, 0.66, o.patches.r * 0.7 + small.g * 0.3), o.woods);
	o.high = mix(0.55, 1.45, smoothstep(0.30, 0.72, o.patches.g * 0.65 + small.a * 0.35)) * mix(0.55, 1.0, smoothstep(0.0, 0.5, o.grows)) * mix(1.0, 0.85, o.woods);
	o.high *= mix(0.55, 1.0, smoothstep(0.0, 0.35, 1.0 - trail));     // trodden beside the way
	return o;
}

// Wind runs over the field in waves; the player pushes the grass aside.
vec3 bent(vec3 w, vec2 root, float along, float size, vec4 h) {
	vec2 way = normalize(vec2(0.8, 0.55));
	float gust = textureLod(noise_map, root / 38.0 - way * TIME * 0.11 * (0.4 + world_wind), 0.0).r;
	float lean = along * along * size * (0.04 + world_wind * (0.08 + 0.62 * smoothstep(0.42, 0.75, gust)));
	w.xz += way * lean + vec2(sin(TIME * 3.1 + root.x * 2.3 + h.x * 6.0), cos(TIME * 2.7 + root.y * 2.1)) * 0.016 * along * (0.5 + world_wind);
	w.y -= lean * lean * 0.6 / max(size, 0.2);
	vec2 off = w.xz - world_player.xz;
	float push = (1.0 - smoothstep(0.25, 0.95, length(off))) * step(abs(w.y - world_player.y), 1.4) * along;
	w.xz += normalize(off + 0.001) * push * 0.36;
	w.y -= push * 0.25 * size;
	return w;
}
