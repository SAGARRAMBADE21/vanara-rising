extends "res://tests/fixtures/enemies/enemy_test.gd"
## What counts as ground: a roof does not, a slope or a low step does. For every kind's height.

var tall: Dictionary = {}


func run() -> void:
	var kinds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json"))
	for kind: String in kinds:
		tall[StringName(kind)] = kinds[kind].height
	await _roof()
	await _climb()
	finish("enemy_footing")


## A slab over the edge, above its head or lower, is not ground.
func _roof() -> void:
	for kind: StringName in tall:
		for under: float in [1.15, 1.6, 2.15, 2.75]:
			for middle: float in [-10.0, -11.55]:  # From before the edge, and from just behind it
				fresh(0.0)
				block(Vector3(0.0, -5.0, 0.0), Vector3(20.0, 10.0, 20.0))
				block(Vector3(0.0, -10.5, 0.0), Vector3(100.0, 1.0, 100.0))
				block(Vector3(0.0, -5.0, -25.0), Vector3(20.0, 10.0, 20.0))
				block(Vector3(0.0, under + 0.1, middle), Vector3(20.0, 0.2, 3.0))
				var foe := enemy(kind, Vector3.ZERO)
				var hero := fighter(Vector3(0.0, 0.0, -18.0 if kind != &"shade_wolf" else -21.0))
				var lowest := 0.0
				var farthest := 0.0
				for i in 360:
					await physics_frame
					lowest = minf(lowest, foe.position.y)
					farthest = minf(farthest, foe.position.z)
					if i > 240 and i % 30 == 0:
						strike(hero, foe, 0.0, 0.0, true)
				var what := "%s, slab %.2f m up at %.2f" % [kind, under, middle]
				check(lowest > -0.5, "%s: it stays off the drop, lowest %.1f" % [what, lowest])
				if under > tall[kind]:
					check(farthest < -8.0, "%s: it goes up to the edge, was at %.1f" % [what, farthest])


## Every kind goes up slopes, a low step and a passage just higher than itself.
func _climb() -> void:
	for kind: StringName in tall:
		for degrees: float in [25.0, 35.0, 45.0]:
			fresh()
			var ramp := block(Vector3(0.0, 0.0, -14.0), Vector3(10.0, 1.0, 20.0))
			ramp.rotation.x = deg_to_rad(degrees)
			var up := await _walk_on(kind)
			check(up.y > 3.0, "%s climbs a slope of %d degrees, reached %.1f" % [kind, degrees, up.y])
		fresh()
		block(Vector3(0.0, 0.05, -8.0), Vector3(10.0, 0.1, 10.0))
		block(Vector3(0.0, tall[kind] + 0.25, -8.0), Vector3(10.0, 0.2, 10.0))
		var through := await _walk_on(kind)
		check(through.z < -14.0, "%s goes up a step and under a roof, reached %.1f" % [kind, through.z])


## Five seconds straight ahead. Returns the greatest height and the last z.
func _walk_on(kind: StringName) -> Vector3:
	await ticks(2)
	var foe := enemy(kind, Vector3.ZERO)
	foe.set_physics_process(false)
	foe.home = Vector3.ZERO
	foe._at_home = true
	var height := 0.0
	for i in 60 * 5:
		foe._wish = Vector3(0.0, 0.0, -5.0)
		foe._move(1.0 / 60.0)
		height = maxf(height, foe.position.y)
		await physics_frame
	return Vector3(0.0, height, foe.position.z)
