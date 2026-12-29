extends Node3D
## Everything that meets Hanuman on the flight. It only tells what happened;
## flight.gd decides what that does to him. Nothing here moves by itself:
## all of it runs from step(), so a pause of the flight stops it too.

signal struck(slow: float, shake: float)
signal boosted(amount: float)
signal held(slow: float, pull: Vector2)
signal mainaka_touched

const PARTS := {
	"CloudTower": preload("res://flight/cloud_tower.gd"),
	"Boulder": preload("res://flight/boulder.gd"),
	"Mainaka": preload("res://flight/mainaka.gd"),
	"Surasa": preload("res://flight/surasa.gd"),
	"Simhika": preload("res://flight/simhika.gd"),
}
const GRACE := 1.5  # seconds after a knock in which a second one does not count

var _grace := 0.0


## `course` answers length(), point_at(), frame_at(), section_at() and section_range().
func setup(course: Object, seed_value: int) -> void:
	clear()
	top_level = true  # the course is in world positions
	transform = Transform3D.IDENTITY
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	for title: String in PARTS:
		var part: Node3D = PARTS[title].new()
		part.name = title
		add_child(part)
		for happening: StringName in [&"struck", &"boosted", &"held", &"touched"]:
			if part.has_signal(happening):
				part.connect(happening, Callable(self, "_on_" + happening))
		part.setup(course, random)


## Once per physics tick, with the body's movement in world positions.
func step(delta: float, distance: float, from: Vector3, to: Vector3) -> void:
	if delta <= 0.0:
		return
	_grace -= delta
	for part in get_children():
		if part.get_parent() == self:  # a listener may have called clear()
			part.step(delta, distance, from, to)


func player_action(id: StringName) -> void:
	for part in get_children():
		if part.has_method("act"):
			part.act(id)


func clear() -> void:
	_grace = 0.0
	for part in get_children():
		remove_child(part)
		part.queue_free()


func _on_struck(slow: float, shake: float) -> void:
	if _grace <= 0.0:
		_grace = GRACE
		struck.emit(slow, shake)


func _on_boosted(amount: float) -> void:
	boosted.emit(amount)


func _on_held(slow: float, pull: Vector2) -> void:
	held.emit(slow, pull)


func _on_touched() -> void:
	mainaka_touched.emit()
