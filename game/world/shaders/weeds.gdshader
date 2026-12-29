shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;
#include "grass_place.gdshaderinc"
// Seed stalks and small tufts from the scans, standing between the blades.

varying vec3 tint;
varying float along;
varying flat vec2 picture;

void vertex() {
	vec3 corner = MODEL_MATRIX[3].xyz;
	vec2 id = floor(corner.xz / cell + 0.5);
	vec4 h = hash4(id + 13.7);
	vec4 h2 = hash4(id + 131.9);
	vec2 root = corner.xz + (h.xy - 0.5) * cell;
	float d = distance(root, world_eye.xz);
	float ring = 1.0 - smoothstep(to * 0.75, to, d);
	Spot spot = spot_at(root);
	along = UV.y;
	float here = mix(spot.grows * 0.62, max(spot.grows, 0.30) * 0.7, spot.woods) * step(0.02, spot.grows);
	if (h.z > here * ring) {
		VERTEX = vec3(0.0);
	} else {
		bool stalk = h2.x < 0.42 * (1.0 - spot.woods);
		float row = stalk ? 2.0 : (h2.x < 0.7 ? 1.0 : 0.0);
		picture = vec2(floor(h2.y * 3.99), row);
		float size = (stalk ? 0.62 : 0.34) * (0.65 + 0.7 * h2.z) * mix(0.7, 1.25, clamp(spot.high - 0.4, 0.0, 1.0)) * mix(0.4, 1.0, ring);
		float turn = h.w * 6.2832;
		mat2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		vec3 v = (VERTEX - corner) * vec3(size * 0.75, size, size * 0.75);
		v.xz = r * v.xz;
		vec3 w = vec3(root.x + v.x, land(root) + v.y - 0.02, root.y + v.z);
		VERTEX = bent(w, root, along, size * 0.6, h);
		NORMAL = normalize(mix(spot.up, vec3(r * NORMAL.xz, NORMAL.y).xzy, 0.4));
		tint = mix(vec3(0.85, 0.92, 0.82), vec3(1.20, 1.08, 0.90), h2.w);
	}
}

void fragment() {
	vec2 uv = vec2(0.5 + (picture.x + mix(0.01, 0.99, UV.x)) / 8.0, (picture.y + 1.0 - mix(0.01, 0.99, UV.y)) * 341.0 / 1024.0);
	vec4 c = texture(pictures, uv);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	c.rgb = mix(c.rgb * tint, vec3(0.80, 0.85, 0.93), world_snowfall * along);
	float shade = mix(0.40, 1.0, smoothstep(0.0, 0.5, along));
	ALBEDO = c.rgb * mix(0.65, 1.0, shade) * mix(1.0, 0.72, world_wetness);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = mix(0.60, 0.30, world_wetness);
	SPECULAR = 0.2;
	AO = shade;
	AO_LIGHT_AFFECT = 0.5;
	BACKLIGHT = c.rgb * vec3(1.25, 1.30, 0.55) * 0.8;
}
