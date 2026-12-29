shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "plant.gdshaderinc"
// Only throws the shadow of trunks and limbs.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	if (distance(root, world_eye) > far_to) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX += plant_wind(VERTEX, root, COLOR.r, 0.0, noise_map);
	}
}
