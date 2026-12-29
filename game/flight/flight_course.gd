extends RefCounted
## The way of the flight, measured in metres from the start. Everything that flies or waits on it is placed with this.

## How far the body may leave the middle, to each side and up and down.
const ROOM := Vector2(45.0, 28.0)

const POINTS: Array[Vector3] = [
	# Out of the storm, low at first, then up through the clouds
	Vector3(486, 420, 700), Vector3(430, 405, 1150), Vector3(80, 385, 1650), Vector3(-330, 410, 2130), Vector3(-500, 500, 2680),
	# Close above the sea of clouds
	Vector3(-310, 548, 3230), Vector3(150, 540, 3730), Vector3(540, 535, 4230), Vector3(600, 540, 4800),
	# Past Mainaka
	Vector3(300, 545, 5300), Vector3(-60, 550, 5800),
	# The vision, higher and in the night
	Vector3(-440, 590, 6300), Vector3(-500, 650, 6880), Vector3(-150, 680, 7380), Vector3(300, 620, 7800),
	# Down to the far shore
	Vector3(460, 460, 8250), Vector3(330, 270, 8650), Vector3(150, 170, 9000),
]
## Where each part begins. The last one goes on to the end.
const SECTIONS := {&"storm": 0.0, &"light": 2300.0, &"mainaka": 4700.0, &"vision": 6000.0, &"shore": 8300.0}
const AHEAD := 15.0

var _curve := Curve3D.new()


func _init() -> void:
	_curve.bake_interval = 5.0
	for i in POINTS.size():
		var along := (POINTS[mini(i + 1, POINTS.size() - 1)] - POINTS[maxi(i - 1, 0)]) \
				/ (3.0 if i == 0 or i == POINTS.size() - 1 else 6.0)
		_curve.add_point(POINTS[i], -along, along)


func length() -> float:
	return _curve.get_baked_length()


## Goes straight on before the start and after the end.
func point_at(distance: float) -> Vector3:
	var on_way := clampf(distance, 0.0, length())
	var point := _curve.sample_baked(on_way)
	return point if on_way == distance else point + direction_at(on_way) * (distance - on_way)


func direction_at(distance: float) -> Vector3:
	var on_way := clampf(distance, 0.0, length())
	return _curve.sample_baked(maxf(on_way - AHEAD, 0.0)).direction_to(_curve.sample_baked(minf(on_way + AHEAD, length())))


## The middle of the way with -Z along it, +X to the right and +Y up.
func frame_at(distance: float) -> Transform3D:
	return Transform3D(Basis.looking_at(direction_at(distance)), point_at(distance))


func section_at(distance: float) -> StringName:
	var found := &"storm"
	for id: StringName in SECTIONS:
		if distance >= SECTIONS[id]:
			found = id
	return found


## Start and end distance. Zero for an unknown id.
func section_range(id: StringName) -> Vector2:
	var ids := SECTIONS.keys()
	var at := ids.find(id)
	if at < 0:
		return Vector2.ZERO
	return Vector2(SECTIONS[id], SECTIONS[ids[at + 1]] if at + 1 < ids.size() else length())
