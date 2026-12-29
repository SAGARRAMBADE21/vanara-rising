shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "plant.gdshaderinc"
// Only throws the shadow of a crown.

uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	if (distance(root, world_eye) > far_to) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX += plant_wind(VERTEX, root, COLOR.r, 0.0, noise_map);
	}
}

void fragment() {
	ALPHA = texture(leaves, UV).a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
}
