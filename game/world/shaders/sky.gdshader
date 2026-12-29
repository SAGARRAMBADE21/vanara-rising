shader_type sky;
render_mode use_half_res_pass;

uniform vec3 top_colour : source_color = vec3(0.1, 0.2, 0.4);
uniform vec3 horizon_colour : source_color = vec3(0.6, 0.65, 0.7);
uniform vec3 ground_colour : source_color = vec3(0.1, 0.1, 0.1);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.9, 0.8);
uniform vec3 cloud_dark : source_color = vec3(0.3, 0.35, 0.42);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.8, 0.5);
uniform float cover = 0.5;
uniform float density = 0.8;
uniform float stars = 0.0;
uniform float sun_size = 0.03;
uniform float glow = 0.6;
uniform float energy = 1.0;
uniform float flash = 0.0;
uniform vec3 flash_colour : source_color = vec3(0.7, 0.6, 1.0);
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

float cloud(vec2 p) {
	float t = TIME * 0.004;
	float a = texture(noise_map, p * 0.09 + vec2(t, t * 0.3)).a;
	float b = texture(noise_map, p * 0.27 + vec2(t * 1.7, 0.0)).r;
	float c = texture(noise_map, p * 0.9 + vec2(t * 3.0, t)).g;
	return a * 0.55 + b * 0.3 + c * 0.15;
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	vec3 base = mix(horizon_colour, top_colour, pow(up, 0.45));
	vec3 light = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	float to_sun = max(dot(dir, light), 0.0);
	base += sun_colour * (pow(to_sun, 7.0) * 0.32 + pow(to_sun, 60.0) * 0.45) * glow;
	if (stars > 0.0 && dir.y > 0.0) {
		vec2 s = dir.xz / (dir.y + 0.35) * 90.0;
		vec2 id = floor(s);
		float r = fract(sin(dot(id, vec2(12.99, 78.23))) * 43758.5);
		float twinkle = 0.7 + 0.3 * sin(TIME * (1.0 + r * 3.0) + r * 40.0);
		base += vec3(0.8, 0.88, 1.0) * step(0.985, r) * smoothstep(0.35, 0.0, length(fract(s) - 0.5)) * stars * twinkle * smoothstep(0.0, 0.3, dir.y);
	}
	float disc = smoothstep(cos(sun_size), cos(sun_size * 0.82), to_sun);
	base += sun_colour * disc * 7.0;
	if (!AT_CUBEMAP_PASS && AT_HALF_RES_PASS) {
		vec4 sum = vec4(0.0);
		if (dir.y > 0.015) {
			vec2 p = dir.xz / (dir.y + 0.09) * 1.5;
			float d = cloud(p);
			float lit = cloud(p + light.xz * 0.22);
			float mask = smoothstep(1.0 - cover, 1.0 - cover + 0.28, d) * density;
			float shade = clamp(0.55 + (d - lit) * 3.2 + pow(to_sun, 5.0) * 0.55, 0.0, 1.3);
			float rim = pow(to_sun, 12.0) * (1.0 - mask) * 1.6;
			sum.rgb = mix(cloud_dark, cloud_light, shade) + sun_colour * rim * glow;
			sum.a = mask * smoothstep(0.015, 0.16, dir.y);
		}
		COLOR = sum.rgb; ALPHA = sum.a;
	} else {
		if (!AT_CUBEMAP_PASS) {
			base = mix(base, HALF_RES_COLOR.rgb, HALF_RES_COLOR.a);
		} else if (dir.y > 0.0) {
			base = mix(base, mix(cloud_dark, cloud_light, 0.5), cover * density * 0.7);
		}
		base = mix(base, ground_colour, smoothstep(0.0, -0.18, dir.y));
		COLOR = (base + flash_colour * flash * (0.35 + 0.65 * up)) * energy;
	}
}
