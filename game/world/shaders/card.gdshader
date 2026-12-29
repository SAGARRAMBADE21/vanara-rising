shader_type spatial;
render_mode cull_disabled, shadows_disabled, world_vertex_coords;
#include "plant.gdshaderinc"
// A tree far away: pictures from eight sides that turn to the eye, with their own normals.

uniform sampler2D card_colour : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D card_normal : filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 10.0);

varying flat vec4 own;
varying flat float shown;
varying flat vec3 right_way;
varying flat vec3 back_way;
varying flat vec3 sides;      // this side, the next one, how near the next one is

void vertex() {
	own = INSTANCE_CUSTOM;     // tint, row + how far the tree is turned, size, height
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 to = world_eye - root;
	shown = plant_shown(length(to));
	back_way = normalize(vec3(to.x, 0.0, to.z));
	right_way = vec3(back_way.z, 0.0, -back_way.x);
	float turn = fract((atan(-to.z, to.x) / 6.2831853) - fract(own.y) + 2.0) * grid.x;
	sides = vec3(floor(turn), mod(floor(turn) + 1.0, grid.x), smoothstep(0.3, 0.7, fract(turn)));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		vec2 corner = VERTEX.xy - root.xy;
		VERTEX = root + right_way * corner.x * own.z + vec3(0.0, corner.y * own.w, 0.0);
	}
}

void fragment() {
	plant_fade(shown, FRAGCOORD.xy);
	float dots = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.00583715, 0.06711056))));
	vec2 cell = vec2(dots < sides.z ? sides.y : sides.x, floor(own.y));
	vec2 uv = (cell + mix(vec2(0.006), vec2(0.994), UV)) / grid;
	float level = textureQueryLod(card_colour, UV / grid).x;
	vec4 c = textureLod(card_colour, uv, level);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 n = textureLod(card_normal, uv, level).rgb * 2.0 - 1.0;
	vec3 wn = normalize(right_way * n.x + vec3(0.0, 1.0, 0.0) * n.y + back_way * n.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec3 tone = c.rgb * mix(vec3(0.84, 0.92, 0.92), vec3(1.16, 1.08, 0.92), own.x);
	tone = mix(tone, vec3(0.80, 0.85, 0.93), world_snowfall * smoothstep(0.2, 0.7, wn.y) * 0.8);
	ALBEDO = tone * mix(1.0, 0.78, world_wetness);
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	BACKLIGHT = tone * vec3(1.15, 1.2, 0.55) * 0.5;
}
