shader_type spatial;
// A wet eye. The white and the iris are one picture, the iris is tinted for each figure.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 iris : source_color = vec3(0.68, 0.47, 0.2);
uniform float gleam = 0.0;          // light of its own, for the cave

void fragment() {
	vec4 c = texture(colour, UV);
	float grey = dot(c.rgb, vec3(0.3, 0.6, 0.1));
	float tint = smoothstep(0.08, 0.3, (max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b))) / max(max(c.r, max(c.g, c.b)), 0.01));
	ALBEDO = mix(c.rgb * vec3(0.86, 0.8, 0.74), iris * grey * 3.2, tint);
	EMISSION = iris * tint * gleam;
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
}
