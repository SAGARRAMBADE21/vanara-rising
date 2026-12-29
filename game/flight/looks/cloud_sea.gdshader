shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;

uniform vec3 light_colour : source_color = vec3(1.0, 0.95, 0.90);
uniform vec3 dark_colour : source_color = vec3(0.13, 0.13, 0.19);
uniform float dark : hint_range(0.0, 1.0) = 0.0;
uniform float tall = 26.0;
uniform float reach = 1200.0;

varying vec3 at;
varying float high;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float waves(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Round heads and narrow folds between them, never above 1.
float billows(vec2 p) {
	p += vec2(TIME * 3.0, 0.0);
	float broad = waves(p * 0.0023);
	float heads = 1.0 - abs(waves(p * 0.0085 + 7.0) * 2.0 - 1.0);
	float small = 1.0 - abs(waves(p * 0.024 + 19.0) * 2.0 - 1.0);
	return broad * 0.45 + sqrt(heads) * 0.38 + sqrt(small) * 0.17;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float still = 1.0 - smoothstep(reach * 0.7, reach, length(VERTEX.xz));
	float here = billows(at.xz);
	high = here;
	float right = billows(at.xz + vec2(9.0, 0.0));
	float back = billows(at.xz + vec2(0.0, 9.0));
	NORMAL = normalize(vec3((here - right) * tall * still, 9.0, (here - back) * tall * still));
	// The top of the highest head is the level of the node plus `tall` / 2.
	VERTEX.y += mix(0.0, (here - 0.5) * tall, still);
	at.y += (here - 0.5) * tall;
}

void fragment() {
	vec2 p = at.xz + vec2(TIME * 3.0, 0.0);
	float fine = waves(p * 0.07) * 0.6 + waves(p * 0.19) * 0.4;
	vec3 colour = mix(light_colour, dark_colour, dark);
	// The folds lie in the shade of the heads.
	ALBEDO = colour * mix(0.52, 1.0, smoothstep(0.3, 0.8, high + (fine - 0.5) * 0.25));
	EMISSION = colour * (1.0 - dark) * 0.12;
	ROUGHNESS = 1.0;
	// Thin where he breaks through.
	float near = length(at - CAMERA_POSITION_WORLD);
	if (smoothstep(6.0, 45.0, near) < hash(FRAGCOORD.xy)) {
		discard;
	}
}
