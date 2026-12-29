shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// One layer of short fur over the skin. FigureLook stacks them.
#include "hair_light.gdshaderinc"
uniform sampler2D strands : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fur : source_color, filter_linear_mipmap;      // rgb colour, a length
uniform vec3 tips : source_color = vec3(0.7, 0.53, 0.32);
uniform float layer : hint_range(0, 1) = 0.5;
uniform float reach = 0.0344;       // metres that a full length stands for
uniform float tile = 24.0;          // strand tiles in a metre
uniform float tuft = 0.8;
global uniform float world_wetness;

void vertex() {
	float len = COLOR.r * reach;
	vec3 comb = TANGENT * CUSTOM0.x + BINORMAL * (1.0 - CUSTOM0.y);
	float h = layer;
	vec3 up = NORMAL;
	if (IN_SHADOW_PASS) {
		VERTEX = vec3(0.0, -100.0, 0.0);
	} else {
		VERTEX += up * len * (0.62 * h) + comb * len * (0.45 * h + 0.45 * h * h);
	}
	strand = (MODEL_NORMAL_MATRIX * (up * 0.5 + comb * (0.45 + 0.9 * h)));
	strand = normalize((VIEW_MATRIX * vec4(strand, 0.0)).xyz);
	NORMAL = normalize(up + comb * 0.25);
}

void fragment() {
	if (COLOR.r < 0.03) {
		discard;
	}
	vec2 at = UV2 * tile;
	vec2 way = (texture(strands, at * 0.5).ba - 0.5) * 0.21;
	float clump = tuft * mix(0.7, 1.4, world_wetness);
	vec4 s = texture(strands, at + way * clump * layer * layer * 2.0);
	vec4 f = texture(fur, UV);
	float wide = clamp(length(fwidth(at)) * 14.0, 0.0, 1.0);        // far away single hairs melt into a coat
	float tall = mix(s.r, 0.62, wide * 0.8);
	float share = smoothstep(0.02, 0.42, COLOR.r);                  // towards bare skin the hairs grow fewer
	tall *= step(s.g, share * 1.02 + wide * 0.3 * share);
	if (tall < layer) {
		discard;
	}
	float tip = smoothstep(0.35, 1.0, layer);
	vec3 c = f.rgb * mix(0.65, 1.3, s.g);
	c = mix(c, tips * mix(0.7, 1.2, s.g), tip * 0.55);
	ALBEDO = c * mix(0.45, 1.0, layer) * mix(1.0, 0.6, world_wetness);
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	AO = mix(0.4, 1.0, layer);
	AO_LIGHT_AFFECT = 0.5;
}

void light() {
	vec3 t = normalize(strand);
	vec2 s = hair_shine(t, LIGHT, VIEW, mix(60.0, 140.0, world_wetness));
	vec3 c = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += c * hair_body(t, NORMAL, LIGHT) / PI;
	SPECULAR_LIGHT += c * (s.x * mix(0.010, 0.06, world_wetness) + s.y * ALBEDO * 0.12) * clamp(dot(NORMAL, LIGHT) + 0.3, 0.0, 1.0);
}
