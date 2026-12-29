shader_type spatial;
render_mode cull_back;

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ground_map : filter_linear_mipmap_anisotropic, repeat_disable; // trail, woods, sand, snow
uniform sampler2DArray colours : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray details : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float half_size = 1024.0;
uniform float skirt = 6.0;
global uniform float world_wetness;
global uniform float world_snowfall;

varying vec3 at;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ivec2 p = clamp(ivec2(round(w.xz + half_size)), ivec2(0), textureSize(height_map, 0) - 1);
	VERTEX.y = texelFetch(height_map, p, 0).r - COLOR.r * skirt;
	vec3 n = textureLod(normal_map, (w.xz + half_size) / (half_size * 2.0), 0.0).xyz;
	n.xy = n.xy * 2.0 - 1.0;
	NORMAL = vec3(n.x, sqrt(max(1.0 - dot(n.xy, n.xy), 0.0)), n.y);
	at = vec3(w.x, VERTEX.y, w.z);
}

// Two scales of the same layer, so the repeat can't be seen from afar.
void layer(float index, vec2 uv, float far, out vec4 c, out vec4 d) {
	c = mix(texture(colours, vec3(uv, index)), texture(colours, vec3(uv * 0.21 + 0.37, index)), 0.25 + far * 0.5);
	d = mix(texture(details, vec3(uv, index)), texture(details, vec3(uv * 0.21 + 0.37, index)), far * 0.6);
}

void fragment() {
	vec2 uv = (at.xz + half_size) / (half_size * 2.0);
	vec3 base = texture(normal_map, uv).xyz;
	vec2 bn = base.xy * 2.0 - 1.0;
	vec3 n = vec3(bn.x, sqrt(max(1.0 - dot(bn, bn), 0.0)), bn.y);
	vec4 g = texture(ground_map, uv);
	float distance_to = length(at - CAMERA_POSITION_WORLD);
	float far = smoothstep(18.0, 130.0, distance_to);
	vec4 macro = texture(noise_map, at.xz / 210.0);
	vec4 mid = texture(noise_map, at.xz / 37.0);
	float edge = (mid.r - 0.5) * 0.5 + (macro.g - 0.5) * 0.35;

	float steep = 1.0 - n.y;
	float w_rock = smoothstep(0.20, 0.36, steep + edge * 0.12);
	float w_snow = smoothstep(0.35, 0.65, g.a + edge * 0.35 + world_snowfall * 0.6) * (1.0 - smoothstep(0.28, 0.5, steep));
	float w_sand = smoothstep(0.35, 0.65, g.b + edge * 0.4);
	vec4 small = texture(noise_map, at.xz / 7.3);
	float ragged = (small.r - 0.5) * 0.75 + (texture(noise_map, at.zx / 2.1).g - 0.5) * 0.35;
	float w_trail = smoothstep(0.28, 0.72, g.r + edge * 0.3 + ragged * 4.0 * g.r * (1.0 - g.r));
	float w_wood = smoothstep(0.3, 0.7, g.g + edge * 0.5);

	vec4 c; vec4 d; vec4 c2; vec4 d2;
	vec2 flat_uv = at.xz / 2.0;
	layer(0.0, flat_uv, far, c, d);
	c.rgb *= mix(vec3(0.82, 0.86, 0.7), vec3(1.12, 1.06, 0.92), macro.r);
	if (w_wood > 0.01) {
		layer(1.0, at.xz / 2.2, far, c2, d2);
		float t = smoothstep(-0.12, 0.12, w_wood - 0.5 + (c2.a - c.a) * 0.35) ;
		c = mix(c, c2, t); d = mix(d, d2, t);
	}
	if (w_trail > 0.01) {
		layer(5.0, at.xz / 3.0, far, c2, d2);
		c2.rgb *= mix(vec3(1.0), vec3(0.62, 0.62, 0.60), max(w_wood * 0.8, small.b * 0.35)) * mix(0.78, 1.08, small.a);
		float t = smoothstep(-0.15, 0.15, w_trail - 0.5 + (c2.a - c.a) * 0.3);
		c = mix(c, c2, t); d = mix(d, d2, t);
	}
	if (w_sand > 0.01) {
		layer(3.0, at.xz / 2.4, far, c2, d2);
		float t = smoothstep(-0.15, 0.15, w_sand - 0.5 + (c2.a - c.a) * 0.3);
		c = mix(c, c2, t); d = mix(d, d2, t);
	}
	vec3 bump = vec3((d.r * 2.0 - 1.0), 0.0, -(d.g * 2.0 - 1.0));
	if (w_rock > 0.01) {
		// Rock is laid on from three sides.
		vec3 b = pow(abs(n), vec3(5.0));
		b /= b.x + b.y + b.z;
		vec4 cx; vec4 dx; vec4 cz; vec4 dz; vec4 cy; vec4 dy;
		layer(2.0, at.zy / 7.0, far, cx, dx);
		layer(2.0, at.xy / 7.0, far, cz, dz);
		layer(2.0, at.xz / 7.0, far, cy, dy);
		vec4 rc = cx * b.x + cz * b.z + cy * b.y;
		vec4 rd = dx * b.x + dz * b.z + dy * b.y;
		vec3 rb = vec3(0.0, -(dx.g * 2.0 - 1.0), dx.r * 2.0 - 1.0) * b.x + vec3(dz.r * 2.0 - 1.0, -(dz.g * 2.0 - 1.0), 0.0) * b.z + vec3(dy.r * 2.0 - 1.0, 0.0, -(dy.g * 2.0 - 1.0)) * b.y;
		float bands = texture(noise_map, vec2(at.y / 46.0, macro.b * 0.35)).g;
		rc.rgb *= mix(vec3(0.62, 0.62, 0.64), vec3(1.16, 1.08, 0.98), bands);
		// Red stone in the east, dark wet stone in the west.
		float red = smoothstep(280.0, 420.0, at.x) * (1.0 - smoothstep(180.0, 300.0, abs(at.z - 50.0)));
		rc.rgb = mix(rc.rgb, rc.rgb * vec3(1.42, 0.86, 0.62), red * 0.85);
		float green = smoothstep(0.45, 0.75, n.y + macro.a * 0.35) * (1.0 - red) * (1.0 - g.a);
		rc.rgb = mix(rc.rgb, rc.rgb * vec3(0.56, 0.72, 0.34), green * 0.8);
		float t = smoothstep(-0.12, 0.12, w_rock - 0.5 + (rc.a - c.a) * 0.3);
		c = mix(c, rc, t); d = mix(d, rd, t); bump = mix(bump, rb * 1.25, t);
	}
	if (w_snow > 0.01) {
		layer(4.0, at.xz / 6.0, far, c2, d2);
		float t = smoothstep(-0.1, 0.1, w_snow - 0.5 + (0.6 - c.a) * 0.25);
		c = mix(c, c2, t); d = mix(d, d2, t);
		bump = mix(bump, vec3(d2.r * 2.0 - 1.0, 0.0, -(d2.g * 2.0 - 1.0)), t);
	}
	vec3 world_n = normalize(n + bump * mix(1.0, 0.45, far));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	float damp = clamp(max(world_wetness, g.b * 0.6) * (1.0 - w_snow), 0.0, 1.0);
	float pools = smoothstep(0.55, 0.8, damp + (0.5 - c.a) * 0.5) * smoothstep(0.93, 0.99, n.y) * step(0.3, world_wetness);
	ALBEDO = c.rgb * (0.78 + 0.4 * macro.r) * mix(1.0, 0.58, damp) * (1.0 - pools * 0.35);
	ROUGHNESS = mix(mix(d.b, 0.35, damp * 0.7), 0.06, pools);
	SPECULAR = mix(0.12, 0.45, max(damp, w_rock * 0.4));
	AO = d.a * base.b;
	AO_LIGHT_AFFECT = 0.35;
}
