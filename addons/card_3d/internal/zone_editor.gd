#reviewed
@tool
extends RefCounted
## Everything a CardZone3D does only in the editor: its warnings, and outlines of where the cards
## and drop area will be. A zone only shows these. It moves nothing, so that opening a scene never
## changes it.

const ZonePreview := preload("res://addons/card_3d/internal/zone_preview.gd")

## The drawing, made on first use. An internal node, so it is not saved with the scene.
var outlines: ZonePreview

var _zone: CardZone3D
var _is_queued := false


func _init(zone: CardZone3D) -> void:
	_zone = zone


## Called for each of the zone's notifications while in the editor.
func on_notification(what: int) -> void:
	match what:
		Node.NOTIFICATION_ENTER_TREE:
			_zone.set_notify_transform(true)  # for the warning about scale
			on_changed()
			_update_table_warnings()
		Node.NOTIFICATION_EXIT_TREE:
			_update_table_warnings()
		Node.NOTIFICATION_CHILD_ORDER_CHANGED:
			_queue_outlines()
		Node3D.NOTIFICATION_TRANSFORM_CHANGED:
			_zone.update_configuration_warnings()


## A setting, the layout or the cards changed.
func on_changed() -> void:
	_zone.update_configuration_warnings()
	_queue_outlines()


func get_warnings() -> PackedStringArray:
	var zone := _zone
	var warnings: PackedStringArray = []
	if not zone.layout:
		warnings.append(
			"There is no layout, so the cards will be in a row. Choose one in the inspector."
		)
	elif not _can_preview(zone.layout):
		warnings.append(
			(
				"The layout's script does not start with @tool, so the editor cannot show where the"
				+ " cards will be. It still works in the game."
			)
		)
	if zone.card_size.x <= 0.0 or zone.card_size.y <= 0.0:
		warnings.append("Card Size must be larger than zero.")
	if zone.drop_size != Vector2.ZERO and (zone.drop_size.x <= 0.0 or zone.drop_size.y <= 0.0):
		warnings.append(
			(
				"Drop Size needs both a width and a height, or nothing can be dropped here."
				+ " Set both to zero to fit it to the cards."
			)
		)

	var zone_scale := zone.global_basis.get_scale() if zone.is_inside_tree() else zone.scale
	if (
		not is_equal_approx(zone_scale.x, zone_scale.y)
		or not is_equal_approx(zone_scale.y, zone_scale.z)
	):
		warnings.append(
			(
				"The zone is stretched, by its own scale or a parent's, so cards will bend as they"
				+ " turn. Use the same scale for x, y and z."
			)
		)

	var is_scene_root := zone.is_inside_tree() and zone.get_tree().edited_scene_root == zone
	if zone.is_inside_tree() and not is_scene_root and not zone._find_table():
		warnings.append(
			(
				"The zone is not below a CardTable3D, so the player cannot hover, click or drag its"
				+ " cards. That is fine if code calls the table's add_zone(), or moves the cards."
			)
		)
	return warnings


## Draws where the cards will be: the cards placed in the zone, or else [member
## CardZone3D.preview_count] examples.
func draw_outlines() -> void:
	_is_queued = false
	var zone := _zone
	if not zone.is_inside_tree():
		return
	if not outlines:
		outlines = ZonePreview.new()
		zone.add_child(outlines, false, Node.INTERNAL_MODE_BACK)

	var count := zone._get_placed_cards().size()
	if count == 0:
		count = zone.preview_count
	var examples: Array[CardNode3D] = []
	if _can_preview(zone._get_layout()):
		for i in count:
			var example := CardNode3D.new()
			example.size = zone.card_size
			examples.append(example)
	var slots: Array[Transform3D] = []
	if not examples.is_empty():
		slots = zone._get_slots_for(examples)

	var drop_area := Rect2(-zone.drop_size / 2.0, zone.drop_size)
	if zone.drop_size == Vector2.ZERO:
		drop_area = Rect2(-zone.card_size / 2.0, zone.card_size)
		drop_area = CardZone3D._expand_rect(drop_area, examples, slots).grow(zone.drop_margin)
	outlines.draw(slots, zone.card_size, drop_area)
	for example in examples:
		example.free()


func _queue_outlines() -> void:
	if not _is_queued:
		_is_queued = true
		draw_outlines.call_deferred()


func _update_table_warnings() -> void:
	var table := _zone._find_table()
	if table:
		table.update_configuration_warnings.call_deferred()


## The editor can only run scripts that are marked with @tool.
static func _can_preview(layout: CardZoneLayout) -> bool:
	var script: Script = layout.get_script()
	return script.is_tool()
