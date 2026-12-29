shader_type spatial;
render_mode world_vertex_coords;
#include "plant.gdshaderinc"
// Five scanned barks; the layer is in the alpha of the vertex colour.

uniform sampler2DArray colours : source_color, filter_linear_mipmap_anisotropic, repeat_enable;    // colour, height
uniform sampler2DArray details : filter_linear_mipmap_anisotropic, repeat_enable;                  // normal x, y, roughness
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float moss = 0.8;

varying flat vec4 own;
varying flat float shown;
varying vec3 at;
varying float high;      // above the root
varying vec3 out_way;

void vertex() {
	own = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	shown = plant_shown(distance(root, world_eye));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		high = VERTEX.y - root.y;
		VERTEX += plant_wind(VERTEX, root, COLOR.r, 0.0, noise_map);
		at = VERTEX;
	}
	out_way = normalize(NORMAL);
}

void fragment() {
	plant_fade(shown, FRAGCOORD.xy);
	float layer = floor(COLOR.a * 8.0);
	vec3 n = normalize(NORMAL);
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	float hand = sign(ux.x * uy.y - uy.x * ux.y);
	vec3 side = normalize(px * uy.y - py * ux.y) * hand;
	vec3 down = normalize(py * ux.x - px * uy.x) * hand;
	vec2 uv = UV;
	float far = length(VERTEX);
	if (far < 7.0) {      // close to the eye the furrows get real depth
		vec3 v = vec3(dot(VIEW, side), dot(VIEW, down), max(dot(VIEW, n), 0.25));
		vec2 go = -v.xy / v.z * 0.030 * (1.0 - smoothstep(4.0, 7.0, far));
		float steps = 12.0;
		float deep = 0.0;
		float before = 0.0;
		for (float i = 0.0; i < steps; i += 1.0) {
			float hole = 1.0 - textureGrad(colours, vec3(UV + go * deep, layer), ux, uy).a;
			if (hole <= deep) {
				deep -= (deep - hole) / max((deep - hole) + (before), 0.001) / steps;
				break;
			}
			before = hole - deep;
			deep += 1.0 / steps;
		}
		uv = UV + go * clamp(deep, 0.0, 1.0);
	}
	vec4 c4 = textureGrad(colours, vec3(uv, layer), ux, uy);
	vec3 d = textureGrad(details, vec3(uv, layer), ux, uy).rgb;
	vec3 c = c4.rgb;
	vec2 bump = (d.rg * 2.0 - 1.0) * 1.25;
	NORMAL = normalize(n + side * bump.x - down * bump.y);
	c *= mix(vec3(0.80, 0.82, 0.86), vec3(1.14, 1.06, 0.95), own.y);
	// Moss where it stays damp: near the ground, on top of limbs, on the shaded side. Lichen in pale patches higher up.
	vec4 k = texture(noise_map, at.xz / 2.3 + at.y / 3.1);
	vec4 k2 = texture(noise_map, vec2(at.x + at.z, at.y) / 0.9);
	float damp = moss * (1.0 - smoothstep(0.4, 4.5, high) * 0.80) * (0.55 + 0.45 * dot(out_way.xz, vec2(-0.3, -0.95)));
	damp = max(damp, moss * smoothstep(0.35, 0.8, out_way.y) * 0.85);
	damp *= layer == 3.0 ? 0.5 : 1.0;
	float green = smoothstep(0.44, 0.66, damp * 0.72 + (k.r - 0.5) * 0.75 + (k2.g - 0.5) * 0.45 + (c4.a - 0.5) * 0.35);
	vec3 moss_tone = mix(vec3(0.040, 0.056, 0.014), vec3(0.115, 0.135, 0.036), k2.r * 0.6 + c4.a * 0.4);
	c = mix(c, moss_tone, green * 0.90);
	float pale = smoothstep(0.60, 0.72, k2.a * 0.6 + k.b * 0.5 + (c4.a - 0.5) * 0.2) * (1.0 - green) * 0.35;
	c = mix(c, vec3(0.27, 0.29, 0.23), pale);
	c *= mix(0.55, 1.0, smoothstep(-0.1, 0.9, high + (k2.r - 0.5) * 0.7));     // splashed dark at the foot
	float snow = world_snowfall * smoothstep(0.35, 0.8, out_way.y + (k2.r - 0.5) * 0.4);
	c = mix(c, vec3(0.84, 0.88, 0.95), snow);
	ALBEDO = c * mix(1.0, 0.62, world_wetness * (1.0 - snow));
	ROUGHNESS = mix(mix(d.b, 0.95, green), 0.38, world_wetness * 0.8);
	SPECULAR = 0.35;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.6, c4.a)) * mix(0.55, 1.0, smoothstep(0.0, 0.8, high + 0.25)) * COLOR.b;
	AO_LIGHT_AFFECT = 0.35;
}
