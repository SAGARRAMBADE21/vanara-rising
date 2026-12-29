// The scanned grounds: what lies where, read without a visible repeat, and how high it stands.
// Layers in the order of art-source/scans/pack_ground.py.
const int GRASS = 0; const int MOSS_LEAVES = 1; const int LITTER = 2; const int CARPET = 3; const int MUD_LEAVES = 4;
const int FOREST_PATH = 5; const int PATH = 6; const int PEBBLES = 7; const int SCREE = 8; const int SAND = 9;
const int SNOW = 10; const int ROCK = 11; const int RED_ROCK = 12; const int MOSS_ROCK = 13; const int PAVING = 14;
const float METRES[15] = float[](2.4, 3.0, 2.0, 1.6, 1.9, 3.1, 2.6, 2.2, 2.9, 5.0, 3.4, 4.6, 5.2, 7.5, 2.4);
const float RELIEF[15] = float[](0.05, 0.06, 0.05, 0.03, 0.03, 0.05, 0.035, 0.075, 0.08, 0.02, 0.05, 0.34, 0.38, 0.34, 0.05);

const vec3 TINT[15] = vec3[](vec3(0.92, 1.0, 0.95), vec3(0.80, 0.98, 1.05), vec3(0.78, 0.96, 1.10), vec3(0.80, 1.0, 1.15), vec3(0.82, 1.06, 1.05),
	vec3(0.92, 1.0, 1.06), vec3(0.80, 0.96, 1.08), vec3(0.95, 1.0, 1.04), vec3(0.92, 1.0, 1.05), vec3(1.0), vec3(1.0), vec3(0.95, 1.0, 1.05), vec3(0.88, 0.98, 1.05), vec3(0.92, 1.0, 1.02), vec3(1.0));

uniform sampler2DArray colours : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray details : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

struct Ground {
	int base; int wood; int trail; int beach; int rock;
	float w_wood; float w_trail; float w_beach; float w_moss_rock; float w_rock; float w_snow;
	float red;
	vec4 macro; vec4 mid;
};

// g is the painted map: trail, woods, beach, snow. n is the broad normal of the land.
Ground ground_at(vec3 at, vec3 n, vec4 g) {
	Ground o;
	o.macro = textureLod(noise_map, at.xz / 210.0, 0.0);
	o.mid = textureLod(noise_map, at.xz / 37.0, 0.0);
	vec4 small = textureLod(noise_map, at.xz / 7.3, 0.0);
	float ragged = (small.r - 0.5) * 0.75 + (textureLod(noise_map, at.zx / 2.1, 0.0).g - 0.5) * 0.35;
	float edge = (o.mid.r - 0.5) * 0.5 + (o.macro.g - 0.5) * 0.35;
	float steep = 1.0 - n.y;
	o.red = smoothstep(280.0, 420.0, at.x) * (1.0 - smoothstep(180.0, 300.0, abs(at.z - 50.0)));
	o.base = small.b * 0.5 + o.mid.b > 0.80 ? MUD_LEAVES : GRASS;
	float deep = o.mid.g * 0.6 + small.a * 0.4;
	o.wood = deep > 0.56 ? CARPET : (deep > 0.44 ? LITTER : MOSS_LEAVES);
	o.trail = g.g + edge * 0.5 > 0.4 && o.red < 0.5 ? FOREST_PATH : PATH;
	o.beach = at.z + (o.mid.r - 0.5) * 30.0 > 600.0 ? SAND : PEBBLES;
	o.rock = o.red + (o.mid.a - 0.5) * 0.4 > 0.5 ? RED_ROCK : ROCK;
	o.w_wood = smoothstep(0.25, 0.7, g.g + edge * 0.5);
	o.w_trail = smoothstep(0.28, 0.72, g.r + edge * 0.3 + ragged * 4.0 * g.r * (1.0 - g.r));
	o.w_beach = smoothstep(0.30, 0.65, g.b + edge * 0.4 + ragged * 0.3);
	o.w_moss_rock = smoothstep(0.085, 0.19, steep + edge * 0.10 + ragged * 0.05) * (1.0 - g.a);
	o.w_rock = smoothstep(0.20, 0.34, steep + edge * 0.12);
	o.w_snow = smoothstep(0.35, 0.65, g.a + edge * 0.35 + world_snowfall * 0.6) * (1.0 - smoothstep(0.28, 0.5, steep));
	return o;
}

float above(float weight, float under, float over) {
	return smoothstep(-0.13, 0.13, weight - 0.5 + (over - under) * 0.42 * (1.0 - abs(weight * 2.0 - 1.0)));
}

// Two shifted copies of a layer, chosen by a slow noise, so that no repeat can be seen.
void read_layer(int layer, vec2 p, vec2 dx, vec2 dy, out vec4 c, out vec3 d) {
	float s = 1.0 / METRES[layer];
	p *= s; dx *= s; dy *= s;
	float k = textureLod(noise_map, p * 0.09, 0.0).g * 14.0;
	float i = floor(k);
	float f = k - i;
	vec2 a = sin(vec2(3.0, 7.0) * i);
	vec2 b = sin(vec2(3.0, 7.0) * (i + 1.0));
	c = textureGrad(colours, vec3(p + a, float(layer)), dx, dy);
	d = textureGrad(details, vec3(p + a, float(layer)), dx, dy).rgb;
	if (f > 0.22) {
		vec4 c2 = textureGrad(colours, vec3(p + b, float(layer)), dx, dy);
		vec3 d2 = textureGrad(details, vec3(p + b, float(layer)), dx, dy).rgb;
		float t = smoothstep(0.3, 0.7, f * 0.8 + 0.1 + (c2.a - c.a) * 0.35) * smoothstep(0.22, 0.32, f);
		t = max(t, smoothstep(0.85, 1.0, f));
		c = mix(c, c2, t);
		d = mix(d, d2, t);
	}
	c.rgb *= TINT[layer];
}

float read_height(int layer, vec2 p, float lod) {
	float s = 1.0 / METRES[layer];
	p *= s;
	float k = textureLod(noise_map, p * 0.09, 0.0).g * 14.0;
	float i = floor(k);
	float f = k - i;
	float h = textureLod(colours, vec3(p + sin(vec2(3.0, 7.0) * i), float(layer)), lod).a;
	float h2 = textureLod(colours, vec3(p + sin(vec2(3.0, 7.0) * (i + 1.0)), float(layer)), lod).a;
	return mix(h, h2, max(smoothstep(0.3, 0.7, f * 0.8 + 0.1 + (h2 - h) * 0.35) * smoothstep(0.22, 0.32, f), smoothstep(0.85, 1.0, f)));
}

vec3 three_sides(vec3 n) {
	vec3 b = pow(abs(n), vec3(6.0));
	return b / (b.x + b.y + b.z);
}

float rock_height(int layer, vec3 at, vec3 b, float lod) {
	float h = 0.0;
	if (b.x > 0.02) { h += read_height(layer, vec2(at.z, -at.y), lod) * b.x; }
	if (b.y > 0.02) { h += read_height(layer, at.xz, lod) * b.y; }
	if (b.z > 0.02) { h += read_height(layer, vec2(at.x, -at.y), lod) * b.z; }
	return h;
}

// How far the surface stands out from the smooth land, in metres along the normal.
float ground_lift(Ground o, vec3 at, vec3 n, float lod) {
	float h = read_height(o.base, at.xz, lod);
	float lift = (h - 0.5) * RELIEF[o.base];
	if (o.w_wood > 0.01) { float h2 = read_height(o.wood, at.xz, lod); float t = above(o.w_wood, h, h2); h = mix(h, h2, t); lift = mix(lift, (h2 - 0.5) * RELIEF[o.wood], t); }
	if (o.w_moss_rock > 0.01) { float h2 = read_height(MOSS_ROCK, at.xz, lod); float t = above(o.w_moss_rock, h, h2); h = mix(h, h2, t); lift = mix(lift, (h2 - 0.5) * RELIEF[MOSS_ROCK], t); }
	if (o.w_trail > 0.01) { float h2 = read_height(o.trail, at.xz, lod); float t = above(o.w_trail, h, h2); h = mix(h, h2, t); lift = mix(lift, (h2 - 0.6) * RELIEF[o.trail] - 0.02, t); }
	if (o.w_beach > 0.01) { float h2 = read_height(o.beach, at.xz, lod); float t = above(o.w_beach, h, h2); h = mix(h, h2, t); lift = mix(lift, (h2 - 0.5) * RELIEF[o.beach], t); }
	if (o.w_rock > 0.01) { float h2 = rock_height(o.rock, at, three_sides(n), lod); float t = above(o.w_rock, h, h2); h = mix(h, h2, t); lift = mix(lift, (h2 - 0.55) * RELIEF[o.rock], t); }
	if (o.w_snow > 0.01) { float h2 = read_height(SNOW, at.xz, lod); lift = mix(lift, (h2 - 0.3) * RELIEF[SNOW] + 0.03, above(o.w_snow, h, 0.6)); }
	return lift;
}

vec3 bump_of(vec3 d) {
	return vec3(d.r * 2.0 - 1.0, 0.0, -(d.g * 2.0 - 1.0));
}

// A rock layer laid on from three sides. bump is in world directions.
void read_rock(int layer, vec3 at, vec3 n, vec3 dx, vec3 dy, out vec4 c, out vec3 d, out vec3 bump) {
	vec3 b = three_sides(n);
	c = vec4(0.0); d = vec3(0.0); bump = vec3(0.0);
	vec4 c2; vec3 d2;
	if (b.x > 0.02) {
		read_layer(layer, vec2(at.z, -at.y), vec2(dx.z, -dx.y), vec2(dy.z, -dy.y), c2, d2);
		c += c2 * b.x; d += d2 * b.x;
		bump += vec3(0.0, d2.g * 2.0 - 1.0, d2.r * 2.0 - 1.0) * b.x;
	}
	if (b.y > 0.02) {
		read_layer(layer, at.xz, dx.xz, dy.xz, c2, d2);
		c += c2 * b.y; d += d2 * b.y;
		bump += bump_of(d2) * b.y;
	}
	if (b.z > 0.02) {
		read_layer(layer, vec2(at.x, -at.y), vec2(dx.x, -dx.y), vec2(dy.x, -dy.y), c2, d2);
		c += c2 * b.z; d += d2 * b.z;
		bump += vec3(d2.r * 2.0 - 1.0, d2.g * 2.0 - 1.0, 0.0) * b.z;
	}
}
