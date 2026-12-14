#reviewed
@tool
extends MeshInstance3D
## Outlines of a zone's card places and drop area, shown only in the editor.

const _CARD := Color(1.0, 0.85, 0.35, 0.9)
const _CARD_FILL := Color(1.0, 0.85, 0.35, 0.12)
const _DROP_AREA := Color(0.4, 0.8, 1.0, 0.8)


func _init() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true  # a zone often lies exactly on the table
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = ImmediateMesh.new()


## The fills face +Z only, so a zone seen from behind shows just its outlines.
func draw(slots: Array[Transform3D], card_size: Vector2, drop_area: Rect2) -> void:
	var outlines := mesh as ImmediateMesh
	outlines.clear_surfaces()
	var card_area := Rect2(-card_size / 2.0, card_size)

	outlines.surface_begin(Mesh.PRIMITIVE_LINES)
	_add_outline(outlines, drop_area, Transform3D.IDENTITY, _DROP_AREA)
	for slot in slots:
		_add_outline(outlines, card_area, slot, _CARD)
	outlines.surface_end()

	if slots.is_empty():
		return
	outlines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	outlines.surface_set_color(_CARD_FILL)
	for slot in slots:
		var corners := _get_corners(card_area)
		for i: int in [0, 2, 1, 0, 3, 2]:
			outlines.surface_add_vertex(slot * corners[i])
	outlines.surface_end()


func _add_outline(outlines: ImmediateMesh, area: Rect2, pose: Transform3D, color: Color) -> void:
	var corners := _get_corners(area)
	outlines.surface_set_color(color)
	for i in 4:
		outlines.surface_add_vertex(pose * corners[i])
		outlines.surface_add_vertex(pose * corners[(i + 1) % 4])


## Anticlockwise, seen from the front.
func _get_corners(area: Rect2) -> PackedVector3Array:
	return [
		Vector3(area.position.x, area.position.y, 0.0),
		Vector3(area.end.x, area.position.y, 0.0),
		Vector3(area.end.x, area.end.y, 0.0),
		Vector3(area.position.x, area.end.y, 0.0),
	]
