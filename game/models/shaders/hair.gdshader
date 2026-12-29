shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Long hair, beards and tufts: ribbons with many painted strands each.
#include "hair_light.gdshaderinc"
uniform sampler2D locks : filter_linear_mipmap_anisotropic, repeat_disable;     // r tone, g depth, b number, a cover
uniform vec3 root : source_color = vec3(0.2, 0.13, 0.09);
uniform vec3 tip : source_color = vec3(0.37, 0.25, 0.15);
global uniform float world_wetness;

void vertex() {
	strand = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * BINORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 l = texture(locks, UV);
	vec3 c = mix(root, tip, smoothstep(0.1, 1.0, COLOR.r + (l.b - 0.5) * 0.5)) * mix(0.75, 1.3, COLOR.g);
	ALBEDO = c * (0.35 + 1.1 * l.r) * mix(0.35, 1.0, l.g) * mix(1.0, 0.65, world_wetness);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	float near_root = smoothstep(0.0, 0.12, COLOR.r);
	AO = mix(0.35, 1.0, l.g) * mix(0.6, 1.0, near_root);
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.55;
	SPECULAR = 0.2;
	ALPHA = clamp(l.a * 1.35, 0.0, 1.0);
}

void light() {
	vec3 t = normalize(strand);
	vec2 s = hair_shine(t, LIGHT, VIEW, mix(90.0, 200.0, world_wetness));
	vec3 c = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += c * hair_body(t, NORMAL, LIGHT) / PI;
	SPECULAR_LIGHT += c * (s.x * mix(0.012, 0.07, world_wetness) + s.y * ALBEDO * 0.22) * clamp(dot(NORMAL, LIGHT) + 0.4, 0.0, 1.0);
}
