extends MeshInstance3D
## An arrow of chevrons that runs in an arc from a card to the pointer, like in Hearthstone.

const _SPACING := 0.8
const _SPEED := 2.5
const _BODY := 0.5
const _HEAD := 1.1
const _OUTLINE := Color(0.12, 0.05, 0.02)

## Where it starts, in the world.
var from := Vector3.ZERO
var color := Color.WHITE
## Ends in a cross instead of a point.
var is_blocked := false

var _time := 0.0
var _pointer := Vector2.ZERO


func _init() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.no_depth_test = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.render_priority = 5
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	mesh = ImmediateMesh.new()


func _process(delta: float) -> void:
	_time += delta
	var camera := get_viewport().get_camera_3d()
	var above_cards := Plane(Vector3.BACK, 1.0)
	var tip: Variant = above_cards.intersects_ray(
		camera.project_ray_origin(_pointer), camera.project_ray_normal(_pointer)
	)
	if visible and tip != null:
		_draw(tip)


## The table keeps events while dragging. This node comes after it in the scene, so it is first.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		_pointer = event.position


func _draw(to: Vector3) -> void:
	var shape := mesh as ImmediateMesh
	shape.clear_surfaces()
	# Leaves the card straight up, then bends towards the pointer
	var middle := Vector3(from.x, lerpf(from.y, to.y, 0.75), (from.z + to.z) / 2.0)
	var length := from.distance_to(middle) + middle.distance_to(to)
	if length < _SPACING:
		return

	shape.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var end_heading := (to - middle).normalized()
	var at := fposmod(_time * _SPEED, _SPACING)
	while at < length - _HEAD:
		var t := at / length
		var place := from.lerp(middle, t).lerp(middle.lerp(to, t), t)
		var heading := from.direction_to(middle).lerp(end_heading, t).normalized()
		# Fades in at the card, so that chevrons do not pop up there
		_add_chevron(shape, place, heading, _BODY, Color(color, minf(1.0, at / 1.5)))
		at += _SPACING
	if is_blocked:
		for angle: float in [PI / 4.0, -PI / 4.0]:
			_add_bar(shape, to, Vector3.RIGHT.rotated(Vector3.BACK, angle), color)
	else:
		_add_chevron(shape, to, end_heading, _HEAD, color)
	shape.surface_end()


## The tip is at [param place].
func _add_chevron(
	shape: ImmediateMesh, place: Vector3, heading: Vector3, size: float, color: Color
) -> void:
	for edge: float in [0.1, 0.0]:
		var tip := place + heading * edge * 1.6
		var side := heading.cross(Vector3.BACK) * (size * 0.75 + edge * 1.2)
		var back := place - heading * (size + edge)
		var notch := place - heading * (size * 0.45 + edge)
		shape.surface_set_color(Color(_OUTLINE, color.a) if edge > 0.0 else color)
		for wing: Vector3 in [side, -side]:
			for corner: Vector3 in [tip, back + wing, notch]:
				shape.surface_add_vertex(corner)


func _add_bar(shape: ImmediateMesh, place: Vector3, along: Vector3, color: Color) -> void:
	for edge: float in [0.08, 0.0]:
		var half := along * (0.75 + edge)
		var side := along.cross(Vector3.BACK) * (0.16 + edge)
		var corners: Array[Vector3] = [-half - side, half - side, half + side, -half + side]
		shape.surface_set_color(_OUTLINE if edge > 0.0 else color)
		for i: int in [0, 1, 2, 0, 2, 3]:
			shape.surface_add_vertex(place + corners[i])
