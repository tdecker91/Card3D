#reviewed
@tool
@icon("res://addons/card_table_3d/icons/card_zone_layout.svg")
@abstract class_name CardZoneLayout
extends Resource
## Decides where the cards in a zone sit.
##
## Extend this and write [method get_slots] to make your own arrangement. Call
## [method Resource.emit_changed] in the setters of your settings, so that changing them moves the
## cards. Hold settings only: one layout can be shared by several zones.
## [br][br]
## Put [code]@tool[/code] at the top of your script to see the places in the editor too.

## Distance between one card and the next towards the player, so that later cards are on top.
@export var depth_step := 0.01:
	set(value):
		depth_step = value
		emit_changed()

## Returns the place of each card, in the same order, relative to the zone. Cards face +Z.
@abstract func get_slots(cards: Array[CardNode3D]) -> Array[Transform3D]


## Returns where a card dropped at [param point] goes. [param slots] are the places it could take,
## laid out with the card already there. The nearest one is right for most layouts.
func get_drop_index(point: Vector3, slots: Array[Transform3D]) -> int:
	var result := 0
	var nearest := INF
	for i in slots.size():
		var offset := point - slots[i].origin
		var distance := offset.x * offset.x + offset.y * offset.y
		if distance < nearest:
			nearest = distance
			result = i
	return result


static func _widest(cards: Array[CardNode3D]) -> Vector2:
	var result := Vector2.ZERO
	for card in cards:
		result = result.max(card.size)
	return result
