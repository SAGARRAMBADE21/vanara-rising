shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Far mountains: one picture for 14 km, with trees and cracks added from noise.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D shape : filter_linear_mipmap_anisotropic;       // xy normal, z forest
uniform sampler2D noise_map : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float world_snowfall;
varying vec3 at;

void vertex() {
	at = VERTEX;
	UV = VERTEX.xz / 14000.0 + 0.5;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec3 s = texture(shape, UV).xyz;
	vec2 slope = s.xy * 2.0 - 1.0;
	vec4 fine = texture(noise_map, at.xz / 210.0);
	vec4 grain = texture(noise_map, at.xz / 47.0);
	float crowns = grain.r * 0.6 + fine.g * 0.4;
	vec3 c = texture(colour, UV).rgb;
	c *= mix(0.72 + 0.56 * fine.r, 0.35 + 1.3 * crowns * crowns, s.z);
	slope += (vec2(fine.g, grain.g) - 0.5) * mix(0.35, 0.8, s.z);
	vec3 n = normalize(vec3(slope.x, sqrt(max(0.05, 1.0 - dot(slope, slope))), slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(c, vec3(0.78, 0.83, 0.9), world_snowfall * smoothstep(0.6, 0.9, n.y) * 0.5);
	ROUGHNESS = 1.0;
	AO = mix(1.0, 0.5 + 0.5 * crowns, s.z);
	AO_LIGHT_AFFECT = 0.4;
}
