shader_type spatial;
render_mode cull_back;
global uniform vec3 world_eye;
global uniform float world_wetness;
global uniform float world_snowfall;
#include "ground.gdshaderinc"

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ground_map : filter_linear_mipmap_anisotropic, repeat_disable; // trail, woods, beach, snow
uniform float half_size = 1024.0;
uniform float skirt = 6.0;
uniform float near_reach = 0.0;    // the fine ground under the eye reaches this far, the squares sink below it
uniform bool fine = false;         // this is the fine ground itself

varying vec3 at;

float land(vec2 p) {
	vec2 g = clamp(p + half_size, vec2(0.0), vec2(half_size * 2.0 - 0.001));
	ivec2 i = ivec2(g);
	vec2 f = g - vec2(i);
	return mix(mix(texelFetch(height_map, i, 0).r, texelFetch(height_map, i + ivec2(1, 0), 0).r, f.x), mix(texelFetch(height_map, i + ivec2(0, 1), 0).r, texelFetch(height_map, i + ivec2(1, 1), 0).r, f.x), f.y);
}

vec3 broad_normal(vec2 uv, float lod) {
	vec2 bn = textureLod(normal_map, uv, lod).xy * 2.0 - 1.0;
	return vec3(bn.x, sqrt(max(1.0 - dot(bn, bn), 0.0)), bn.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = (w.xz + half_size) / (half_size * 2.0);
	vec3 n = broad_normal(uv, 0.0);
	if (fine) {
		w.y = land(w.xz);
		float d = distance(w.xz, world_eye.xz);
		float amount = 1.0 - smoothstep(near_reach * 0.6, near_reach * 0.95, d);
		if (amount > 0.0) {
			Ground o = ground_at(w, n, textureLod(ground_map, uv, 0.0));
			w += n * ground_lift(o, w, n, 2.0 + 3.0 * smoothstep(5.0, near_reach, d)) * amount;
		}
		w.y -= COLOR.r * 0.35;
	} else {
		ivec2 p = clamp(ivec2(round(w.xz + half_size)), ivec2(0), textureSize(height_map, 0) - 1);
		w.y = texelFetch(height_map, p, 0).r - COLOR.r * skirt;
		vec2 off = abs(w.xz - round(world_eye.xz));
		w.y -= step(max(off.x, off.y), near_reach - 2.5) * 3.0;
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = n;
	at = w;
}

void fragment() {
	vec2 uv = (at.xz + half_size) / (half_size * 2.0);
	vec3 base = texture(normal_map, uv).xyz;
	vec3 n = broad_normal(uv, 0.0);
	vec4 g = texture(ground_map, uv);
	Ground o = ground_at(at, n, g);
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	float far = smoothstep(25.0, 160.0, length(at - CAMERA_POSITION_WORLD));

	vec4 c; vec3 d; vec4 c2; vec3 d2; float t;
	read_layer(o.base, at.xz, dx.xz, dy.xz, c, d);
	c.rgb *= mix(vec3(0.80, 0.88, 0.72), vec3(1.14, 1.06, 0.92), o.macro.r);
	if (o.w_wood > 0.01) {
		read_layer(o.wood, at.xz, dx.xz, dy.xz, c2, d2);
		t = above(o.w_wood, c.a, c2.a);
		c = mix(c, c2, t); d = mix(d, d2, t);
	}
	if (o.w_moss_rock > 0.01) {
		read_layer(MOSS_ROCK, at.xz, dx.xz, dy.xz, c2, d2);
		c2.rgb = mix(c2.rgb, vec3(dot(c2.rgb, vec3(0.4))) * vec3(1.5, 0.95, 0.65), o.red * 0.8);
		t = above(o.w_moss_rock, c.a, c2.a);
		c = mix(c, c2, t); d = mix(d, d2, t);
	}
	if (o.w_trail > 0.01) {
		read_layer(o.trail, at.xz, dx.xz, dy.xz, c2, d2);
		c2.rgb *= mix(0.80, 1.12, o.mid.a);
		t = above(o.w_trail, c.a, c2.a);
		c = mix(c, c2, t); d = mix(d, d2, t);
	}
	if (o.w_beach > 0.01) {
		read_layer(o.beach, at.xz, dx.xz, dy.xz, c2, d2);
		t = above(o.w_beach, c.a, c2.a);
		c = mix(c, c2, t); d = mix(d, d2, t);
	}
	vec3 bump = bump_of(d);
	float strength = 1.0;
	if (o.w_rock > 0.01) {
		vec3 rock_bump;
		read_rock(o.rock, at, n, dx, dy, c2, d2, rock_bump);
		// From afar the rock is read again at a larger size: beds and joints in place of grain.
		if (far > 0.02) {
			vec4 c3; vec3 d3; vec3 b3;
			read_rock(o.rock, at * 0.23, n, dx * 0.23, dy * 0.23, c3, d3, b3);
			c2 = mix(c2, c3, far * 0.65);
			rock_bump = mix(rock_bump, b3, far * 0.7);
		}
		float bands = texture(noise_map, vec2(at.y / 46.0, o.macro.b * 0.35)).g;
		c2.rgb *= mix(vec3(0.70, 0.70, 0.72), vec3(1.16, 1.10, 1.00), bands);
		float streak = texture(noise_map, vec2(dot(at.xz, vec2(0.7, 0.7)) / 5.0, at.y / 60.0)).r;
		c2.rgb *= mix(1.0, 0.62, smoothstep(0.55, 0.75, streak) * (1.0 - n.y));
		float green = smoothstep(0.42, 0.72, n.y + (o.mid.a - 0.4) * 0.6 + (c2.a - 0.5) * 0.2) * (1.0 - o.red) * (1.0 - g.a);
		c2.rgb = mix(c2.rgb, vec3(dot(c2.rgb, vec3(0.33))) * vec3(0.72, 0.95, 0.30), green * 0.75);
		t = above(o.w_rock, c.a, c2.a);
		c = mix(c, c2, t); d = mix(d, d2, t); bump = mix(bump, rock_bump, t);
		strength = mix(1.0, 1.25, t);
	}
	if (o.w_snow > 0.01) {
		read_layer(SNOW, at.xz, dx.xz, dy.xz, c2, d2);
		t = above(o.w_snow, c.a, 0.6);
		c = mix(c, c2, t); d = mix(d, d2, t); bump = mix(bump, bump_of(d2), t);
	}
	vec3 world_n = normalize(n + bump * strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	float damp = clamp(max(world_wetness, g.b * 0.6) * (1.0 - o.w_snow), 0.0, 1.0);
	float pools = smoothstep(0.55, 0.8, damp + (0.5 - c.a) * 0.6) * smoothstep(0.93, 0.99, n.y) * step(0.3, world_wetness);
	ALBEDO = c.rgb * (0.80 + 0.36 * o.macro.r) * mix(1.0, 0.55, damp) * (1.0 - pools * 0.35);
	ROUGHNESS = mix(mix(max(d.b, 0.45), 0.32, damp * 0.7), 0.05, pools);
	SPECULAR = mix(0.30, 0.5, damp);
	AO = mix(0.45, 1.0, smoothstep(0.05, 0.55, c.a)) * base.b;
	AO_LIGHT_AFFECT = 0.35;
}
