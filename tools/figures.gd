extends SceneTree
# Pictures of a figure on a small stage: godot --path game --script ../tools/figures.gd -- <folder> <id> <anim or -> name:ex,ey,ez:tx,ty,tz:fov ...
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(900, 1000)
	var a := OS.get_cmdline_user_args()
	var look: Script = load("res://models/figure_look.gd")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var e := env.environment
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	var s := ProceduralSkyMaterial.new()
	s.sky_top_color = Color(0.30, 0.42, 0.58); s.sky_horizon_color = Color(0.72, 0.72, 0.70); s.ground_bottom_color = Color(0.16, 0.14, 0.11); s.ground_horizon_color = Color(0.5, 0.47, 0.42)
	e.sky.sky_material = s
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.3
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 212, 0)
	sun.light_color = Color(1, 0.92, 0.82); sun.light_energy = 2.2; sun.shadow_enabled = true; sun.directional_shadow_max_distance = 12
	root.add_child(sun)
	var floor := MeshInstance3D.new()
	floor.mesh = PlaneMesh.new(); (floor.mesh as PlaneMesh).size = Vector2(30, 30)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.32, 0.29, 0.25); m.roughness = 0.9; floor.material_override = m
	root.add_child(floor)
	for i in range(0, 1):
		var body: Node3D = (load("res://models/characters/%s.glb" % a[1]) as PackedScene).instantiate()
		look.dress(body, StringName(a[1]))
		root.add_child(body)
		var p := body.find_children("*", "AnimationPlayer", true, false)
		if a[2] != "-" and p.size():
			var parts := a[2].split("@")
			(p[0] as AnimationPlayer).play(parts[0])
			(p[0] as AnimationPlayer).seek(float(parts[1]) if parts.size() > 1 else 0.0, true)
			(p[0] as AnimationPlayer).pause()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for i in 6:
		await process_frame
	for spec in a.slice(3):
		var q := spec.split(":")
		var v := func(t: String) -> Vector3:
			var n := t.split(",")
			return Vector3(float(n[0]), float(n[1]), float(n[2]))
		cam.fov = float(q[3])
		cam.look_at_from_position(v.call(q[1]), v.call(q[2]))
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var wide := mini(image.get_width(), int(image.get_height() * 0.9))
		image.get_region(Rect2i((image.get_width() - wide) / 2, 0, wide, image.get_height())).save_jpg("%s/%s.jpg" % [a[0], q[0]], 0.95)
		print("%s %.2f ms gpu, %d draws, %d triangles" % [q[0], RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
