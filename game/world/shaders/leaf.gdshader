shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, world_vertex_coords;
#include "plant.gdshaderinc"
// Scanned twigs on bent cards. The normals of the mesh follow the round boughs, the atlas adds each leaf.

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D details : filter_linear_mipmap_anisotropic, repeat_disable;     // normal x, y and how much light goes through
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

varying flat vec4 own;
varying flat float shown;
varying vec3 at;
varying float up_side;

void vertex() {
	own = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	shown = plant_shown(distance(root, world_eye));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX += plant_wind(VERTEX, root, COLOR.r, COLOR.g, noise_map);
		at = VERTEX;
	}
	up_side = normalize(NORMAL).y;
}

void fragment() {
	plant_fade(shown, FRAGCOORD.xy);
	vec4 c = texture(leaves, UV);
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec3 flat_way = normalize(cross(py, px));
	float edge_on = smoothstep(0.04, 0.24, abs(dot(flat_way, VIEW)));    // a card seen from its edge would show as a line
	ALPHA = c.a * edge_on;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 d = texture(details, UV).rgb;
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	float hand = sign(ux.x * uy.y - uy.x * ux.y);
	vec3 side = normalize(px * uy.y - py * ux.y) * hand;
	vec3 down = normalize(py * ux.x - px * uy.x) * hand;
	vec2 bump = (d.rg * 2.0 - 1.0) * (FRONT_FACING ? 1.0 : -1.0);
	NORMAL = normalize((FRONT_FACING ? NORMAL : -NORMAL) + (side * bump.x - down * bump.y) * 0.85);
	vec3 tone = c.rgb;
	float dry = smoothstep(0.62, 1.0, own.x) * 0.45 + smoothstep(0.90, 1.0, COLOR.a) * 0.55;
	tone = mix(tone, dot(tone, vec3(0.4, 0.5, 0.1)) * vec3(1.75, 1.15, 0.42), dry * 0.6);
	tone *= mix(vec3(0.82, 0.90, 0.92), vec3(1.16, 1.10, 0.96), COLOR.a);
	float snow = world_snowfall * smoothstep(0.25, 0.75, up_side) * step(170.0, at.y + 60.0 * world_snowfall);
	tone = mix(tone, vec3(0.80, 0.85, 0.93), snow);
	float light_in = COLOR.b;
	ALBEDO = tone * mix(0.55, 1.0, light_in) * mix(1.0, 0.78, world_wetness);
	ROUGHNESS = mix(0.58, 0.32, world_wetness);
	SPECULAR = 0.38;
	AO = mix(0.25, 1.0, light_in);
	AO_LIGHT_AFFECT = 0.35;
	BACKLIGHT = tone * vec3(1.25, 1.30, 0.55) * d.b * 1.1 * mix(0.35, 1.0, light_in) * (1.0 - snow);
}
