extends "res://../tools/shots.gd"
## The same views under different light: godot --path game --script ../tools/light_bench.gd -- <folder> <look;look;...> <name:mood:x,y,z:tx,ty,tz> ...
## A look is a name and settings: soft=sdfgi_enabled:true,scale:0.77,sun_energy:4 (settings of the environment, the sun with sun_, or `scale`, `msaa`, `taa`).


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(1600, 900)
	world = (load("res://world/world.gd") as GDScript).new()
	root.add_child(world)
	moods = world.moods
	var camera := Camera3D.new()
	camera.far = 6000.0
	camera.fov = 62.0
	root.add_child(camera)
	camera.make_current()
	for spec in args.slice(2):
		var part := spec.split(":")
		moods.follow = camera
		camera.global_position = _point(part[2])
		camera.look_at(_point(part[3]))
		if world.has_method("focus"):
			world.focus(camera.global_position, true)
		var i := 0
		for look in args[1].split(";"):
			moods.current = &""
			moods.change(StringName(part[1]), 0.0)
			var pair := look.split("=", true, 1)
			if pair.size() > 1:
				for one in pair[1].split(","):
					_tune(one.get_slice(":", 0), str_to_var(one.get_slice(":", 1)))
			for n in 70:
				await process_frame
			var from := Time.get_ticks_usec()
			for n in 40:
				await process_frame
			var spent := (Time.get_ticks_usec() - from) / 40000.0
			root.get_texture().get_image().save_jpg(args[0].path_join("%s_%d_%s.jpg" % [part[0], i, pair[0]]), 0.9)
			print("%s %s  %.1f ms a frame, %d MB" % [part[0], pair[0], spent, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
			i += 1
	quit()


func _tune(key: String, value: Variant) -> void:
	match key:
		"scale":
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			root.scaling_3d_scale = value
		"msaa":
			root.msaa_3d = value
		"taa":
			root.use_taa = value
		_:
			if key.begins_with("sun_"):
				moods.sun.set(key.trim_prefix("sun_"), value)
			else:
				moods.environment.set(key, value)
