shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 at;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float waves(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float swell(vec2 p) {
	return waves(p * 0.021 + TIME * 0.22) * 1.6 + waves(p * vec2(0.063, 0.05) - TIME * 0.35) * 0.7 + waves(p * 0.17 + TIME * 0.6) * 0.25;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float here = swell(at.xz);
	// Far away the waves are smaller than a pixel.
	float seen = 1.0 - smoothstep(400.0, 2500.0, length(VERTEX));
	vec3 up = normalize(vec3(here - swell(at.xz + vec2(3.0, 0.0)), mix(9.0, 2.2, seen), here - swell(at.xz + vec2(0.0, 3.0))));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = mix(vec3(0.006, 0.035, 0.065), vec3(0.03, 0.15, 0.18), clamp(here * 0.35, 0.0, 1.0));
	ROUGHNESS = mix(0.32, 0.12, seen);
	SPECULAR = 0.5;
}
