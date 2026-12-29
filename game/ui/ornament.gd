extends Control
## A lotus over a line of waves.

const UI := preload("res://ui/theme.gd")


func _draw() -> void:
	var foot := Vector2(size.x / 2.0, size.y - 24.0)
	for step: int in [-3, 3, -2, 2, -1, 1, 0]:
		var tip := Vector2.UP.rotated(step * 0.42) * (foot.y - 4.0) * (1.0 - absf(step) * 0.09)
		var side := tip.orthogonal() * 0.3
		var petal := PackedVector2Array()
		for i in 33:
			var t := i / 16.0
			# Up one edge of the petal and down the other.
			var bend := tip * 0.5 + (side if t <= 1.0 else -side)
			t = minf(t, 2.0 - t)
			petal.append(foot + 2.0 * t * (1.0 - t) * bend + t * t * tip)
		draw_polyline(petal, UI.SAFFRON if step == 0 else UI.BRASS, 2.0, true)
	var wave := PackedVector2Array()
	for x in range(0, int(size.x) + 1, 4):
		wave.append(Vector2(x, size.y - 8.0 + 5.0 * sin((x - foot.x) * TAU / 64.0)))
	draw_polyline(wave, UI.BRASS, 2.0, true)
