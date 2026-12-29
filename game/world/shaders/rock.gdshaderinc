#include "plant.gdshaderinc"
#include "ground.gdshaderinc"

uniform float size = 1.0;     // of the pictures on the stone

varying flat vec4 own;
varying flat float shown;
varying vec3 at;
varying vec3 out_way;

void vertex() {
	own = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	shown = plant_shown(distance(root, world_eye) - own.z * 14.0);
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	plant_fade(shown, FRAGCOORD.xy);
	vec3 n = normalize(out_way);
	float red = smoothstep(280.0, 420.0, at.x) * (1.0 - smoothstep(180.0, 300.0, abs(at.z - 50.0)));
	int layer = red > 0.5 ? RED_ROCK : ROCK;
	vec3 p = at / size;
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec4 c; vec3 d; vec3 bump;
	read_rock(layer, p, n, dx, dy, c, d, bump);
	float far = smoothstep(20.0, 140.0, length(at - CAMERA_POSITION_WORLD));
#ifdef CLIFF
	vec4 c2; vec3 d2; vec3 bump2;
	read_rock(layer, p * 0.27, n, dx * 0.27, dy * 0.27, c2, d2, bump2);
	c.rgb = mix(c.rgb, c2.rgb, 0.35 + far * 0.35);
	bump = mix(bump, bump2, far * 0.7) + bump2 * 0.5;
#endif
	vec3 wn = normalize(n + bump * 1.2);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec4 k = texture(noise_map, at.xz / 3.1 + at.y / 4.7);
	vec4 k2 = texture(noise_map, (at.xz + at.y * 0.6) / 0.8);
	float streak = texture(noise_map, vec2(dot(at.xz, vec2(0.7, 0.7)) / 5.0, at.y / 60.0)).r;
	vec3 tone = c.rgb * mix(0.80, 1.14, own.x) * mix(1.0, 0.6, smoothstep(0.52, 0.75, streak) * smoothstep(0.5, 0.0, n.y));
	float green = smoothstep(0.42, 0.62, wn.y * 0.62 + (k.r - 0.5) * 0.9 + (k2.r - 0.5) * 0.4 - red * 0.6 - smoothstep(150.0, 200.0, at.y));
	tone = mix(tone, mix(vec3(0.055, 0.075, 0.018), vec3(0.15, 0.18, 0.045), k2.g) * (0.6 + 0.8 * c.a), green * 0.85);
	float snow = smoothstep(0.4, 0.75, wn.y + (k2.r - 0.5) * 0.4) * max(world_snowfall, smoothstep(176.0, 200.0, at.y));
	tone = mix(tone, vec3(0.78, 0.82, 0.88), snow);
	ALBEDO = tone * mix(1.0, 0.55, world_wetness * (1.0 - snow));
	ROUGHNESS = mix(mix(max(d.b, 0.5), 0.95, green), 0.32, world_wetness * 0.8);
	SPECULAR = 0.4;
	AO = mix(0.45, 1.0, smoothstep(0.05, 0.55, c.a)) * mix(0.5, 1.0, COLOR.b);
	AO_LIGHT_AFFECT = 0.3;
}
