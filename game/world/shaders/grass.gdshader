shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
#include "grass_place.gdshaderinc"
// Tufts of blades around the eye. The node moves in whole steps of the grid, so each tuft keeps its place in the world.

varying vec3 tint;
varying float along;
varying flat float picture;

void vertex() {
	vec3 corner = MODEL_MATRIX[3].xyz;
	vec2 id = floor(corner.xz / cell + 0.5);
	vec4 h = hash4(id);
	vec4 h2 = hash4(id + 71.3);
	vec2 root = corner.xz + (h.xy - 0.5) * cell;
	float d = distance(root, world_eye.xz);
	float ring = (from <= 0.0 ? 1.0 : smoothstep(from - 2.0, from + 1.0, d)) * (1.0 - smoothstep(to * 0.70, to, d));
	Spot spot = spot_at(root);
	float here = spot.grows * (0.35 + 0.65 * ring);
	along = UV.y;
	if (ring <= 0.0 || h.z > here) {
		VERTEX = vec3(0.0);
	} else {
		// A tuft: the same blades, turned, some short, some twice as long. COLOR: where the blade is in the tuft, its own chance.
		float sparse = clamp((here - h.z) * 5.0, 0.35, 1.0);
		float size = spot.high * (0.60 + 0.75 * h2.x * h2.x + 0.25 * h2.w) * sparse * mix(0.35, 1.0, ring);
		float turn = h.w * 6.2832;
		mat2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		vec3 v = VERTEX - corner;
		vec2 foot = r * (COLOR.rg - 0.5) * 2.0 * cell * 0.75;
		vec2 off = r * (v.xz - (COLOR.rg - 0.5) * 2.0 * cell * 0.75);
		vec3 w;
		w.xz = root + foot + off * mix(size, 1.0, 0.25);
		w.y = land(root + foot) + v.y * size - 0.015;
		w = bent(w, root, along, size * 0.45, h);
		VERTEX = w;
		vec3 face = vec3(r * NORMAL.xz, NORMAL.y).xzy;
		NORMAL = normalize(mix(spot.up, face, 0.42));
		// Its picture: mostly green strips, straw where the ground is dry and for the old outer blades.
		float dry = 0.05 + 0.30 * smoothstep(0.52, 0.74, spot.patches.a) + 0.12 * h2.z;
		picture = COLOR.b < dry ? 12.0 + floor(COLOR.b / dry * 3.99) : floor(fract(COLOR.b * 7.13 + h.x) * 11.99);
		float macro = textureLod(noise_map, root / 210.0, 0.0).r;
		tint = mix(vec3(0.86, 0.92, 0.80), vec3(1.16, 1.06, 0.92), macro * 0.6 + h2.y * 0.4) * (0.80 + 0.38 * h2.w);
		tint = mix(tint, tint * vec3(1.18, 1.02, 0.80), smoothstep(0.35, 0.7, spot.patches.a) * 0.7);
		tint *= mix(1.0, 0.82, spot.woods);
	}
}

void fragment() {
	vec2 uv = vec2((picture + mix(0.06, 0.94, UV.x)) / 32.0, 1.0 - along * 0.97 - 0.01);
	vec3 c = texture(pictures, uv).rgb * tint;
	float shade = mix(0.30, 1.0, smoothstep(0.0, 0.65, along));     // light does not reach the foot
	c = mix(c, vec3(0.80, 0.85, 0.93), world_snowfall * along);
	ALBEDO = c * mix(0.62, 1.05, shade) * mix(1.0, 0.72, world_wetness);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = mix(0.60, 0.30, world_wetness);
	SPECULAR = 0.22 * along;
	AO = shade;
	AO_LIGHT_AFFECT = 0.55;
	BACKLIGHT = c * vec3(1.25, 1.30, 0.55) * 0.85 * along;
}
