shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#include "plant.gdshaderinc"
// A tree far away: one picture that turns to the eye, with its own normals.

uniform sampler2D card_colour : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D card_normal : filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(4.0, 3.0);

varying flat vec4 own;
varying flat float shown;
varying flat vec3 right_way;
varying flat vec3 back_way;

void vertex() {
	own = INSTANCE_CUSTOM;     // tint, cell, size, height factor
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 to = world_eye - root;
	shown = plant_shown(length(to));
	back_way = normalize(vec3(to.x, 0.0, to.z));
	right_way = vec3(back_way.z, 0.0, -back_way.x);
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		vec3 w = root + right_way * VERTEX.x * own.z + vec3(0.0, VERTEX.y * own.w, 0.0);
		w += plant_wind(w, root, 0.0, 0.0, card_normal) * 0.0;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	}
	vec2 cell = vec2(mod(own.y, grid.x), floor(own.y / grid.x));
	UV = (cell + mix(vec2(0.004), vec2(0.996), UV)) / grid;
}

void fragment() {
	plant_fade(shown, FRAGCOORD.xy);
	vec4 c = texture(card_colour, UV);
	float level = textureQueryLod(card_colour, UV).x;
	ALPHA = clamp(c.a * (1.0 + max(level - 0.5, 0.0) * 0.30), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 n = texture(card_normal, UV).rgb * 2.0 - 1.0;
	vec3 wn = normalize(right_way * n.x + vec3(0.0, 1.0, 0.0) * n.y + back_way * n.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec3 tone = c.rgb * 1.28 * mix(vec3(0.86, 0.95, 0.90), vec3(1.16, 1.08, 0.9), own.x);
	tone = mix(tone, vec3(0.86, 0.90, 0.97), world_snowfall * smoothstep(0.2, 0.7, wn.y) * 0.8);
	ALBEDO = tone * mix(1.0, 0.78, world_wetness);
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	BACKLIGHT = tone * vec3(1.05, 1.15, 0.55) * 0.45;
}
