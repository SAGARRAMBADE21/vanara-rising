extends MeshInstance3D
## Stand-in: a steep golden peak over green flanks. The tip is the origin and nothing is above it.

const HEIGHT := 600.0
const RADIUS := 300.0
const RINGS := 44
const SIDES := 72

var _rock := StandardMaterial3D.new()


func build() -> void:
	_rock.vertex_color_use_as_albedo = true
	_rock.roughness = 0.95
	_rock.emission_enabled = true
	_rock.emission = Color(1.0, 0.72, 0.35)
	_rock.emission_energy_multiplier = 0.0
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.02
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS + 1:
		var part := pow(float(ring) / RINGS, 1.6)
		for side in SIDES:
			var angle := TAU * side / SIDES
			var at := Vector3(cos(angle), 0.0, sin(angle)) * RADIUS * part
			# Ridges are only ever cut into the cone, more so further down.
			var cut := (0.5 - 0.5 * noise.get_noise_2d(at.x, at.z)) * 90.0 * minf(part * 4.0, 1.0)
			at.y = -HEIGHT * pow(part, 0.7) - cut
			var green := smoothstep(-60.0, -170.0, at.y + cut * 0.6)
			tool.set_color(Color(0.62, 0.47, 0.27).lerp(Color(0.13, 0.24, 0.12), green))
			tool.add_vertex(at)
	for ring in RINGS:
		for side in SIDES:
			var a := ring * SIDES + side
			var b := ring * SIDES + (side + 1) % SIDES
			for corner: int in [a, a + SIDES, b, b, a + SIDES, b + SIDES]:
				tool.add_index(corner)
	tool.generate_normals()
	tool.set_material(_rock)
	mesh = tool.commit()


## A slow warm glow, no flash.
func greet() -> void:
	if is_inside_tree():
		var glow := create_tween()
		glow.tween_property(_rock, "emission_energy_multiplier", 0.35, 0.8)
		glow.tween_property(_rock, "emission_energy_multiplier", 0.0, 3.0)
