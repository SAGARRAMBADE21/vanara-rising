#include "plant.gdshaderinc"

#ifdef CLIFF
uniform sampler2DArray colour_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
#define READ(map, p) texture(map, vec3(p, 2.0))
#else
uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
#define READ(map, p) texture(map, p)
#endif
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float size = 2.6;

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
	vec3 b = pow(abs(n), vec3(4.0));
	b /= b.x + b.y + b.z;
	vec3 p = at / size + own.y * 7.0;
	vec3 c = READ(colour_map, p.zy).rgb * b.x + READ(colour_map, p.xz).rgb * b.y + READ(colour_map, p.xy).rgb * b.z;
	vec4 dx = READ(detail_map, p.zy);
	vec4 dy = READ(detail_map, p.xz);
	vec4 dz = READ(detail_map, p.xy);
	vec4 d = dx * b.x + dy * b.y + dz * b.z;
	vec3 bump = vec3(0.0, -(dx.g * 2.0 - 1.0), dx.r * 2.0 - 1.0) * b.x + vec3(dy.r * 2.0 - 1.0, 0.0, -(dy.g * 2.0 - 1.0)) * b.y + vec3(dz.r * 2.0 - 1.0, -(dz.g * 2.0 - 1.0), 0.0) * b.z;
	vec3 wn = normalize(n + bump * 1.15);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec4 k = texture(noise_map, at.xz / 3.1 + at.y / 4.7);
	vec4 k2 = texture(noise_map, (at.xz + at.y * 0.6) / 0.8);
	float red = smoothstep(280.0, 420.0, at.x) * (1.0 - smoothstep(180.0, 300.0, abs(at.z - 50.0)));
	c = mix(c, c * vec3(1.42, 0.86, 0.62), red * 0.85) * mix(0.82, 1.12, own.x);
	float green = smoothstep(0.42, 0.62, wn.y * 0.62 + (k.r - 0.5) * 0.9 + (k2.r - 0.5) * 0.4 - red * 0.6 - smoothstep(150.0, 200.0, at.y));
	c = mix(c, mix(vec3(0.055, 0.085, 0.018), vec3(0.17, 0.22, 0.05), k2.g), green * 0.85);
	float snow = smoothstep(0.4, 0.75, wn.y + (k2.r - 0.5) * 0.4) * max(world_snowfall, smoothstep(176.0, 200.0, at.y));
	c = mix(c, vec3(0.88, 0.92, 0.98), snow);
	ALBEDO = c * mix(1.0, 0.58, world_wetness * (1.0 - snow));
	ROUGHNESS = mix(mix(d.b, 0.95, green), 0.32, world_wetness * 0.8);
	SPECULAR = 0.4;
	AO = d.a * mix(0.5, 1.0, COLOR.b);
	AO_LIGHT_AFFECT = 0.3;
}
