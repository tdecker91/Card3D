#reviewed
@tool
@icon("res://addons/card_table_3d/icons/card_fan_layout.svg")
class_name CardFanLayout
extends CardZoneLayout
## Cards spread along an arc, like a hand of cards.

## Radius of the circle the cards sit on. Larger is flatter.
@export var radius := 14.0:
	set(value):
		radius = value
		emit_changed()
## Angle from the first card to the last when the hand is full.
@export_range(0.0, 180.0, 1.0, "suffix:°") var max_angle := 45.0:
	set(value):
		max_angle = value
		emit_changed()
## Angle between cards while they all fit.
@export_range(0.0, 45.0, 0.5, "suffix:°") var card_angle := 8.0:
	set(value):
		card_angle = value
		emit_changed()


func get_slots(cards: Array[CardNode3D]) -> Array[Transform3D]:
	var slots: Array[Transform3D] = []
	var count := cards.size()
	var step := deg_to_rad(card_angle)
	if count > 1:
		step = minf(step, deg_to_rad(max_angle) / (count - 1))
	for i in count:
		var angle := ((count - 1) / 2.0 - i) * step
		var origin := Vector3(-sin(angle) * radius, (cos(angle) - 1.0) * radius, i * depth_step)
		slots.append(Transform3D(Basis(Vector3.BACK, angle), origin))
	return slots
