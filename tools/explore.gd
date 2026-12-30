extends SceneTree
## Opens the world to look around in: walk or fly, jump between the main places, change the light.
## godot --path game --script ../tools/explore.gd --windowed --resolution 1600x900

const PLACES := [
	["Pampa lake, dawn", &"dawn", Vector2(-470, -262), Vector3(-590, 85, -430)],
	["Forest trail", &"forest", Vector2(-262, -268), Vector3(-240, 70, -235)],
	["Before Kishkindha", &"golden", Vector2(60, -190), Vector3(168, 80, -178)],
	["Red cliffs", &"cliffs", Vector2(400, 90), Vector3(520, 120, 30)],
	["Snow mountains", &"snow", Vector2(190, -690), Vector3(100, 260, -1500)],
	["Southern shore", &"muster", Vector2(236, 700), Vector3(-900, 40, 900)],
]


func _initialize() -> void:
	var screen := CanvasLayer.new()
	var text := Label.new()
	text.position = Vector2(24, 18)
	text.add_theme_font_size_override(&"font_size", 22)
	text.add_theme_constant_override(&"outline_size", 6)
	text.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	text.text = "Building the world, about 10 seconds ..."
	screen.add_child(text)
	root.add_child(screen)
	for i in 4:
		await process_frame
	var world: Node3D = (load("res://world/world.gd") as GDScript).new()
	root.add_child(world)
	var eye := Eye.new()
	eye.world = world
	eye.text = text
	root.add_child(eye)
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--check":  # a picture of every place, then close
		for i in PLACES.size():
			eye.go(i)
			for frame in 70:
				await process_frame
			root.get_texture().get_image().save_jpg(args[1].path_join("%d.jpg" % (i + 1)), 0.85)
			print(text.text.split("\n")[0], "  ", Engine.get_frames_per_second(), " frames a second")
		quit()


class Eye extends Camera3D:
	const HELP := "%s\nW A S D move   mouse look   Shift faster   E up   Q down\n1-6 places   F walk or fly (%s)   L next light (%s)   H hide this   Esc close\n%d frames a second"
	var world: Node3D
	var text: Label
	var place := 0
	var flying := false
	var turn := Vector2.ZERO
	var lights: Array = []

	func _ready() -> void:
		far = 14000.0
		fov = 65.0
		make_current()
		for row: Array in PLACES:
			lights.append(row[1])
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		go(0)

	func go(index: int) -> void:
		place = index
		var row: Array = PLACES[index]
		var at: Vector2 = row[2]
		position = Vector3(at.x, world.terrain.height_at(at.x, at.y) + 2.6, at.y)
		var aim: Vector3 = row[3]
		look_at(Vector3(aim.x, maxf(aim.y, world.terrain.height_at(aim.x, aim.z) + 3.0), aim.z))
		turn = Vector2(rotation.y, rotation.x)
		world.moods.follow = self
		world.moods.change(row[1], 0.0)

	func _input(event: InputEvent) -> void:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			turn -= event.relative * 0.0022
			turn.y = clampf(turn.y, -1.5, 1.5)
		elif event is InputEventMouseButton and event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6: go(event.physical_keycode - KEY_1)
				KEY_F: flying = not flying
				KEY_H: text.visible = not text.visible
				KEY_L: world.moods.change(lights[(lights.find(world.moods.current) + 1) % lights.size()], 2.0)
				KEY_ESCAPE: get_tree().quit()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	func _process(delta: float) -> void:
		rotation = Vector3(turn.y, turn.x, 0.0)
		var key := func(code: Key) -> float: return 1.0 if Input.is_physical_key_pressed(code) else 0.0
		var step := Vector3(key.call(KEY_D) - key.call(KEY_A), 0.0, key.call(KEY_S) - key.call(KEY_W))
		var fast := Input.is_physical_key_pressed(KEY_SHIFT)
		if flying:
			step = global_basis * step + Vector3.UP * (key.call(KEY_E) - key.call(KEY_Q))
			position += step.limit_length() * delta * (120.0 if fast else 30.0)
			position.y = maxf(position.y, world.terrain.height_at(position.x, position.z) + 1.0)
		else:
			step = Basis(Vector3.UP, turn.x) * step
			position += step.limit_length() * delta * (16.0 if fast else 6.0)
			position.y = lerpf(position.y, world.terrain.height_at(position.x, position.z) + 2.2, 1.0 - exp(-10.0 * delta))
		text.text = HELP % [PLACES[place][0], "flying" if flying else "walking", world.moods.current, Engine.get_frames_per_second()]
