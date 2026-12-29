class_name FigureLook
## Gives a figure its skin, fur, hair and eyes after the model is loaded: FigureLook.dress(body, &"hanuman").

const SHADERS := "res://models/shaders/%s.gdshader"
const PICTURES := "res://textures/characters/%s.png"
const LAYERS := 18
## Colours that are not painted: hair at the root and tip, fur tips, iris (linear) and the size of the figure against its first build.
const LOOKS := {
	&"hanuman": {hair = [Vector3(0.030, 0.013, 0.007), Vector3(0.11, 0.050, 0.020)], tips = Vector3(0.46, 0.245, 0.085), iris = Vector3(0.42, 0.19, 0.035)},
}


static func dress(body: Node, id: StringName) -> void:
	var look: Dictionary = LOOKS.get(id, {})
	if look.is_empty():
		return
	var made := {}
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var known := mesh.surface_get_material(i)
			var kind := known.resource_name if known else ""
			if not made.has(kind):
				made[kind] = _material(kind, id, look)
			if made[kind]:
				(node as MeshInstance3D).set_surface_override_material(i, made[kind])


static func _material(kind: String, id: StringName, look: Dictionary) -> Material:
	match kind:
		"skin":
			var skin := _shader("skin", {colour = "%s_skin" % id, relief = "%s_relief" % id})
			var last := skin
			for i in LAYERS:
				var fur := _shader("fur", {strands = "fur_strands", fur = "%s_fur" % id})
				fur.set_shader_parameter("layer", (i + 1.0) / LAYERS)
				fur.set_shader_parameter("tips", _shown(look.tips))
				last.next_pass = fur
				last = fur
			return skin
		"hair", "tuft":
			var hair := _shader("hair", {locks = "hair_locks"})
			var tones: Array = look.hair
			hair.set_shader_parameter("root", _shown(tones[0] if kind == "hair" else look.tips * 0.18))
			hair.set_shader_parameter("tip", _shown(tones[1] if kind == "hair" else look.tips * 0.62))
			return hair
		"eye":
			var eye := _shader("eye", {colour = "eye"})
			eye.set_shader_parameter("iris", _shown(look.iris))
			return eye
		"teeth", "tongue":
			var teeth := StandardMaterial3D.new()
			teeth.albedo_texture = load(PICTURES % "teeth") if kind == "teeth" else null
			teeth.albedo_color = Color(0.8, 0.74, 0.62) if kind == "teeth" else Color(0.42, 0.16, 0.14)
			teeth.roughness = 0.3
			return teeth
		"lash":
			var lash := StandardMaterial3D.new()
			lash.albedo_texture = load(PICTURES % "lash")
			lash.albedo_color = Color(0.08, 0.05, 0.04)
			lash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			lash.cull_mode = BaseMaterial3D.CULL_DISABLED
			return lash
	return null


static func _shown(c: Vector3) -> Color:
	return Color(c.x, c.y, c.z).linear_to_srgb()


static func _shader(name: String, pictures: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS % name)
	for key: String in pictures:
		m.set_shader_parameter(key, load(PICTURES % pictures[key]))
	return m
