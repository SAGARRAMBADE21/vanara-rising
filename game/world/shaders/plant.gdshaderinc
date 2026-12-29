// Shared by everything that grows: distance levels and wind.
global uniform vec3 world_eye;
global uniform float world_wind;
global uniform float world_wetness;
global uniform float world_snowfall;
global uniform vec3 world_player;

uniform float near_from = 0.0;    // shown from here
uniform float far_to = 60.0;      // to here
uniform float fade_over = 5.0;

// 1 = whole, 0 = away. Negative = fading in from the near side, so both levels fill the same pixels.
float plant_shown(float d) {
	float in_near = near_from <= 0.0 ? 1.0 : smoothstep(near_from - fade_over, near_from, d);
	float in_far = 1.0 - smoothstep(far_to - fade_over, far_to, d);
	return in_near < 1.0 ? (in_near <= 0.0 ? 0.0 : 2.0 + in_near) : in_far;
}

void plant_fade(float shown, vec2 pixel) {
	float dots = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	if (shown > 1.5) {
		if (dots < 1.0 - (shown - 2.0)) {
			discard;
		}
	} else if (dots > shown) {
		discard;
	}
}

vec3 plant_wind(vec3 w, vec3 root, float sway, float flutter, sampler2D noise) {
	vec2 way = normalize(vec2(0.8, 0.55));
	float gust = textureLod(noise, root.xz / 170.0 - way * TIME * 0.045 * (0.5 + world_wind), 0.0).r;
	gust = 0.25 + 1.5 * smoothstep(0.3, 0.8, gust);
	float force = world_wind * gust;
	float high = max(w.y - root.y, 0.0);
	float beat = sin(TIME * 1.1 + dot(root.xz, vec2(0.13, 0.17)));
	float lean = high * high * 0.0016 * force * (0.7 + 0.45 * beat);
	float bough = sway * force * 0.24 * sin(TIME * 1.9 + dot(w.xz, vec2(0.31, 0.23)) + w.y * 0.4);
	vec3 move = vec3(way.x, 0.0, way.y) * (lean + bough) + vec3(0.0, bough * 0.5 - lean * 0.15, 0.0);
	float quick = TIME * (4.2 + 4.0 * world_wind);
	move += flutter * (0.012 + 0.055 * force) * vec3(sin(quick + w.x * 5.1 + w.y * 3.0), sin(quick * 1.13 + w.z * 4.3), sin(quick * 0.91 + w.z * 5.7 + w.y * 2.0));
	return move;
}
