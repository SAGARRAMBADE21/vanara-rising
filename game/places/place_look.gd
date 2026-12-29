extends RefCounted
## What a place looks like: props, people and closed gates. A missing model shows a plain stand-in.


static func prop(id: String) -> Node3D:
	var path := "res://models/props/%s.glb" % id
	if ResourceLoader.exists(path):
		return (load(path) as PackedScene).instantiate()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	var node := MeshInstance3D.new()
	node.mesh = box
	node.position.y = 0.25
	var holder := Node3D.new()
	holder.add_child(node)
	return holder


static func person(spec: Dictionary) -> Node3D:
	var model := CharacterModel.new()
	model.add_to_group("hidden_in_cinematics")  # the scene brings its own figures
	model.setup(StringName(spec.model))
	model.rotation.y = deg_to_rad(spec.get("yaw", 0.0))
	var anim := StringName(spec.get("anim", "idle"))
	if anim != &"idle":
		model.hold(anim)
	return model


## The prop with something solid in it, so that nobody walks through a closed gate.
static func gate(id: String) -> Node3D:
	var node := prop(id)
	if node.find_children("*", "CollisionShape3D", true, false).is_empty():
		var size := bounds(node)
		var box := BoxShape3D.new()
		box.size = size.size
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = size.get_center()
		var body := StaticBody3D.new()
		body.collision_mask = 0
		body.add_child(shape)
		node.add_child(body)
	return node


static func bounds(node: Node3D) -> AABB:
	var all := AABB()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var pose := Transform3D.IDENTITY
		var up: Node = mesh
		while up != node:
			pose = (up as Node3D).transform * pose
			up = up.get_parent()
		var box := pose * mesh.get_aabb()
		all = box if all.size == Vector3.ZERO else all.merge(box)
	return all
