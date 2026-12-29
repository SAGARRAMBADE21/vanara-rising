shader_type spatial;
render_mode diffuse_burley;
// Skin with pores, sweat and rain, and light that bleeds through it.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_default_white, filter_linear_mipmap_anisotropic;    // xy normal, z roughness
uniform sampler2D pores : hint_normal, filter_linear_mipmap;
global uniform float world_wetness;
uniform float glow : hint_range(0, 1) = 0.35;

void fragment() {
	vec4 r = texture(relief, UV);
	float bare = 1.0 - smoothstep(0.1, 0.4, COLOR.r);
	ALBEDO = texture(colour, UV).rgb * mix(1.0, 0.75, world_wetness);
	NORMAL_MAP = vec3(r.xy, 1.0);
	ROUGHNESS = mix(r.z, 0.22, world_wetness * 0.8);
	SPECULAR = 0.45;
	SSS_STRENGTH = glow * bare;
	BACKLIGHT = vec3(0.10, 0.028, 0.012) * bare;
}
