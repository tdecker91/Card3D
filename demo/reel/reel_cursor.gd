extends Control
## A drawn mouse pointer for the reel, as the real one is not recorded.

const SHAPE: PackedVector2Array = [
	Vector2(0, 0),
	Vector2(0, 34),
	Vector2(8, 26),
	Vector2(14, 40),
	Vector2(20, 37),
	Vector2(14, 24),
	Vector2(25, 24),
]

## Shrinks a little while the button is down.
var pressed := false:
	set(value):
		pressed = value
		queue_redraw()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var size_scale := 0.85 if pressed else 1.0
	var points := PackedVector2Array()
	for point in SHAPE:
		points.append(point * size_scale)
	var shadow := PackedVector2Array()
	for point in points:
		shadow.append(point + Vector2(3, 4))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.3))
	draw_colored_polygon(points, Color.WHITE)
	points.append(points[0])
	draw_polyline(points, Color(0.1, 0.1, 0.1), 2.5, true)
	if pressed:
		draw_arc(Vector2.ZERO, 16.0, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 3.0, true)
