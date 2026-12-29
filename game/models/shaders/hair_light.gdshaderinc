// Light on hair: it scatters along the strand, and shines in two bands, one white and one in the colour of the hair.
varying vec3 strand;      // direction of the hair in view space

vec2 hair_shine(vec3 t, vec3 l, vec3 v, float sharp) {
	vec3 h = normalize(l + v);
	float a = dot(t, h);
	float s = sqrt(max(0.0, 1.0 - a * a));
	float fade = smoothstep(-1.0, 0.0, a);
	return vec2(pow(s, sharp), pow(s, sharp * 0.22)) * fade;
}

float hair_body(vec3 t, vec3 n, vec3 l) {
	float a = dot(t, l);
	float along = sqrt(max(0.0, 1.0 - a * a));
	float wrap = clamp((dot(n, l) + 0.35) / 1.35, 0.0, 1.0);
	return wrap * mix(1.0, along, 0.6);
}
