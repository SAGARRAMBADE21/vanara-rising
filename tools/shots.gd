extends SceneTree
## Takes pictures of the world. godot --path game --script ../tools/shots.gd -- <folder> <name:mood:x,y,z:tx,ty,tz> ...
## y is the height above the ground when written as +2.

var world: Node3D
var moods: Node3D


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(1600, 900)
	var started := Time.get_ticks_msec()
	var script: GDScript = load("res://world/world.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	world = script.new()
	root.add_child(world)
	print("world built in ", Time.get_ticks_msec() - started, " ms")
	moods = world.moods
	var camera := Camera3D.new()
	camera.far = 6000.0
	camera.fov = 62.0
	root.add_child(camera)
	camera.make_current()
	for spec in args.slice(1):
		var part := spec.split(":")
		moods.change(StringName(part[1]), 0.0)
		camera.global_position = _point(part[2])
		camera.look_at(_point(part[3]))
		moods.follow = camera
		if world.has_method("focus"):
			world.focus(camera.global_position, true)
		for i in 50:
			await process_frame
		var from := Time.get_ticks_usec()
		for i in 40:
			await process_frame
		var spent := (Time.get_ticks_usec() - from) / 40000.0
		root.get_texture().get_image().save_jpg(args[0].path_join(part[0] + ".jpg"), 0.88)
		print("%s  %.1f ms a frame, %d draws, %.1f M triangles, %d MB video memory" % [part[0], spent, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
	quit()


func _point(text: String) -> Vector3:
	var v := text.split(",")
	var at := Vector3(float(v[0]), float(v[1]), float(v[2]))
	if v[1].begins_with("+"):
		at.y += world.terrain.height_at(at.x, at.z)
	return at
