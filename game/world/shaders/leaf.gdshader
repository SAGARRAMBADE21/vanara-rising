shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "plant.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float thick = 0.0;     // 0 thin leaf, 1 no light through it

varying flat vec4 own;
varying flat float shown;
varying vec3 at;
varying float up_side;

void vertex() {
	own = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	shown = plant_shown(distance(root, world_eye));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0 / 1.0);
	} else {
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		w += plant_wind(w, root, COLOR.r, COLOR.g, noise_map);
		at = w;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	}
	up_side = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	plant_fade(shown, FRAGCOORD.xy);
	vec4 c = texture(leaves, UV);
	// Leaves thin out in small mipmaps, so more cover is kept there.
	float level = textureQueryLod(leaves, UV).x;
	ALPHA = clamp(c.a * (1.0 + max(level - 0.5, 0.0) * 0.32), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 tone = c.rgb;
	float dry = smoothstep(0.55, 1.0, own.x) * 0.55 + smoothstep(0.86, 1.0, COLOR.a) * 0.35;
	tone = mix(tone, tone * vec3(1.55, 1.18, 0.55), dry * 0.6);
	tone *= mix(vec3(0.86, 0.95, 0.90), vec3(1.14, 1.08, 0.94), COLOR.a);
	tone *= 1.28;
	float snow = world_snowfall * smoothstep(0.25, 0.75, up_side) * step(170.0, at.y + 60.0 * world_snowfall);
	tone = mix(tone, vec3(0.86, 0.90, 0.97), snow);
	float light_in = COLOR.b;
	ALBEDO = tone * mix(0.42, 1.0, light_in) * mix(1.0, 0.78, world_wetness);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = mix(0.62, 0.34, world_wetness);
	SPECULAR = 0.35;
	AO = mix(0.35, 1.0, light_in);
	AO_LIGHT_AFFECT = 0.45;
	BACKLIGHT = tone * vec3(1.05, 1.15, 0.55) * 0.85 * light_in * (1.0 - thick) * (1.0 - snow);
}
