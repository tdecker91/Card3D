extends Camera3D
## Looks at the table from any seat, height and distance, and glides there.

signal turned(by: Vector2)
signal zoomed(by: float)

## Degrees around the table, away from the seat.
var around := 0.0
## Degrees above the table. 90 looks straight down.
var above := 55.0
var distance := 22.0
## Seconds to get most of the way to a new place.
var glide_time := 0.25
## Direction of the seat in radians, and the point on the table to look at from there.
var seat_angle := 0.0
var seat_target := Vector3(0.0, 0.0, 1.4)
## Pixels at the left that something covers. The table is centred in the rest.
var covered_width := 0.0

var _angle := 0.0
var _above := deg_to_rad(55.0)
var _distance := 22.0
var _target := Vector3(0.0, 0.0, 1.4)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		turned.emit(event.relative * 0.3)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoomed.emit(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoomed.emit(1.0)


func _process(delta: float) -> void:
	var blend := 1.0
	if glide_time > 0.0:
		blend = 1.0 - exp(-2.0 * delta / Engine.time_scale / glide_time)
	_angle = lerp_angle(_angle, seat_angle + deg_to_rad(around), blend)
	_above = lerpf(_above, deg_to_rad(above), blend)
	_distance = lerpf(_distance, distance, blend)
	_target = _target.lerp(seat_target, blend)

	basis = Basis(Vector3.UP, _angle) * Basis(Vector3.RIGHT, -_above)
	position = _target + basis.z * _distance
	var height := 2.0 * _distance * tan(deg_to_rad(fov) / 2.0)
	var pixel := height / get_viewport().get_visible_rect().size.y
	h_offset = lerpf(h_offset, -covered_width / 2.0 * pixel, blend)
