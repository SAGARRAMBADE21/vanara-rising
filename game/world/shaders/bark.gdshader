shader_type spatial;
#include "plant.gdshaderinc"

uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float moss = 0.8;

varying flat vec4 own;
varying flat float shown;
varying vec3 at;
varying vec3 local;
varying vec3 out_way;

void vertex() {
	own = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	shown = plant_shown(distance(root, world_eye));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		local = VERTEX;
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		w += plant_wind(w, root, COLOR.r, 0.0, noise_map);
		at = w;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	}
	out_way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	plant_fade(shown, FRAGCOORD.xy);
	vec3 c = texture(colour_map, UV).rgb;
	vec4 d = texture(detail_map, UV);
	vec3 n = normalize(NORMAL);
	vec3 side = normalize(dFdx(VERTEX) * dFdy(UV.y) - dFdy(VERTEX) * dFdx(UV.y));
	side = normalize(side - n * dot(side, n));
	vec3 along = cross(n, side);
	vec2 bump = (d.rg * 2.0 - 1.0) * 1.1;
	NORMAL = normalize(n + side * bump.x - along * bump.y);
	c *= mix(vec3(0.78, 0.80, 0.86), vec3(1.12, 1.04, 0.92), own.y) * tint;
	// Moss where it stays damp: near the ground, on top of limbs, on the shaded side.
	vec4 k = texture(noise_map, at.xz / 2.3 + at.y / 3.1);
	vec4 k2 = texture(noise_map, vec2(at.x + at.z, at.y) / 0.9);
	float damp = moss * (1.0 - smoothstep(0.5, 5.5, local.y) * 0.75) * (0.55 + 0.45 * dot(out_way.xz, vec2(-0.3, -0.95)));
	damp = max(damp, moss * smoothstep(0.35, 0.8, out_way.y) * 0.9);
	float green = smoothstep(0.42, 0.62, damp * 0.75 + (k.r - 0.5) * 0.7 + (k2.g - 0.5) * 0.45 + (d.a - 0.5) * 0.25);
	vec3 moss_tone = mix(vec3(0.055, 0.085, 0.018), vec3(0.17, 0.22, 0.045), k2.r);
	c = mix(c, moss_tone, green * 0.88);
	float snow = world_snowfall * smoothstep(0.35, 0.8, out_way.y + (k2.r - 0.5) * 0.4);
	c = mix(c, vec3(0.88, 0.92, 0.98), snow);
	ALBEDO = c * mix(1.0, 0.62, world_wetness * (1.0 - snow));
	ROUGHNESS = mix(mix(d.b, 0.95, green), 0.38, world_wetness * 0.8);
	SPECULAR = 0.35;
	AO = d.a * mix(0.55, 1.0, smoothstep(0.0, 0.8, local.y + 0.25)) * COLOR.b;
	AO_LIGHT_AFFECT = 0.3;
}
