class_name CharacterModel
extends Node3D
## Shows a character. It never moves the body: the controller owns movement.

const LOOPING: Array[StringName] = [&"idle", &"walk", &"run", &"sprint", &"fall", &"guard", &"pray", &"sit", &"climb", &"cheer", &"talk"]
const FALLBACK := {
	&"sprint": &"run", &"run": &"walk", &"walk": &"idle", &"fall": &"jump", &"land": &"idle",
	&"attack_2": &"attack_1", &"attack_3": &"attack_1", &"heavy": &"attack_1", &"parry": &"guard",
	&"guard": &"idle", &"roar": &"cheer", &"cheer": &"idle", &"talk": &"idle", &"down": &"sit",
	&"sit": &"idle", &"pray": &"idle", &"climb": &"walk", &"dodge": &"jump", &"hit": &"idle",
}
const BONES := {
	&"hand_r": "hand.R", &"hand_l": "hand.L", &"head": "head", &"chest": "chest", &"foot_l": "foot.L", &"foot_r": "foot.R",
}

var id: StringName
var skeleton: Skeleton3D
var player: AnimationPlayer
var meshes: Array[MeshInstance3D] = []
var walk_speed := 2.2
var run_speed := 6.5
var sprint_speed := 11.0

var _body: Node3D
var _current: StringName = &""
var _acting := false
var _act_left := 0.0
var _held: StringName = &""
var _flash_tween: Tween


func setup(model_id: StringName) -> void:
	id = model_id
	if _body:
		_body.queue_free()
	meshes.clear()
	skeleton = null
	player = null
	var path := "res://models/characters/%s.glb" % id
	if ResourceLoader.exists(path):
		_body = (load(path) as PackedScene).instantiate()
		add_child(_body)
		_collect(_body)
	else:
		_body = _stand_in()
		add_child(_body)
	if player:
		for anim in player.get_animation_list():
			player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR if StringName(anim) in LOOPING else Animation.LOOP_NONE
		_play(&"idle", 0.0)


func set_motion(speed: float, grounded: bool) -> void:
	if _acting or _held != &"":
		return
	if not grounded:
		_play(&"fall", 0.2)
	elif speed < 0.25:
		_play(&"idle", 0.25)
	elif speed < (walk_speed + run_speed) * 0.5:
		_play(&"walk", 0.2, clampf(speed / walk_speed, 0.6, 1.8))
	elif speed < (run_speed + sprint_speed) * 0.5:
		_play(&"run", 0.2, clampf(speed / run_speed, 0.7, 1.5))
	else:
		_play(&"sprint", 0.2, clampf(speed / sprint_speed, 0.8, 1.4))


## Plays an action once, stretched to last exactly `seconds`.
func act(anim: StringName, seconds: float, blend := 0.08) -> void:
	_acting = true
	_act_left = seconds
	if player:
		var name_found := _resolve(anim)
		if name_found != &"":
			_current = name_found
			player.stop(true)
			player.play(name_found, blend, player.get_animation(name_found).length / maxf(seconds, 0.02))


func stop_act() -> void:
	_acting = false
	_current = &""


func acting() -> bool:
	return _acting


## Loops a pose until release() is called with the same name.
func hold(anim: StringName) -> void:
	if _held == anim:
		return
	_held = anim
	_acting = false
	_current = &""
	_play(anim, 0.15)


func release(anim: StringName) -> void:
	if _held == anim:
		_held = &""
		_current = &""


func bone_position(bone: StringName) -> Vector3:
	if skeleton:
		var index := skeleton.find_bone(BONES.get(bone, String(bone)))
		if index >= 0:
			return skeleton.global_transform * skeleton.get_bone_global_pose(index).origin
	return global_transform * Vector3(0.35, 1.3, -0.4)


func flash(color: Color, seconds: float) -> void:
	if Settings.get_value("reduced_flash"):
		color.a *= 0.3
	if _flash_tween:
		_flash_tween.kill()
	var overlay := StandardMaterial3D.new()
	overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay.albedo_color = Color(color.r, color.g, color.b, 0.45 * color.a)
	for mesh in meshes:
		mesh.material_overlay = overlay
	_flash_tween = create_tween()
	_flash_tween.tween_property(overlay, "albedo_color:a", 0.0, seconds)
	_flash_tween.tween_callback(func() -> void:
		for mesh in meshes:
			mesh.material_overlay = null)


func _process(delta: float) -> void:
	if _acting:
		_act_left -= delta
		if _act_left <= 0.0:
			stop_act()


func _play(anim: StringName, blend: float, speed := 1.0) -> void:
	if not player:
		return
	var name_found := _resolve(anim)
	if name_found == &"":
		return
	if _current != name_found:
		_current = name_found
		player.play(name_found, blend)
	player.speed_scale = speed if not _acting else 1.0


func _resolve(anim: StringName) -> StringName:
	var tried := 0
	while tried < 6:
		if player.has_animation(anim):
			return anim
		if not FALLBACK.has(anim):
			return &""
		anim = FALLBACK[anim]
		tried += 1
	return &""


func _collect(node: Node) -> void:
	if node is Skeleton3D:
		skeleton = node
	elif node is AnimationPlayer:
		player = node
	elif node is MeshInstance3D:
		meshes.append(node)
	for child in node.get_children():
		_collect(child)


func _stand_in() -> Node3D:
	var holder := Node3D.new()
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.height = 2.0
	capsule.radius = 0.4
	body.mesh = capsule
	body.position.y = 1.0
	holder.add_child(body)
	var nose := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 0.2, 0.4)
	nose.mesh = box
	nose.position = Vector3(0.0, 1.6, -0.45)
	holder.add_child(nose)
	meshes = [body, nose]
	return holder
