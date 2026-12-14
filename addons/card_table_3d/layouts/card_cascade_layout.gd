#reviwed
@tool
@icon("res://addons/card_table_3d/icons/card_cascade_layout.svg")
class_name CardCascadeLayout
extends CardZoneLayout
## Cards overlapping down a column, like a solitaire tableau. The first card stays put.

## Distance from one card down to the next.
@export var step := 0.8:
	set(value):
		step = value
		emit_changed()


func get_slots(cards: Array[CardNode3D]) -> Array[Transform3D]:
	var slots: Array[Transform3D] = []
	for i in cards.size():
		slots.append(Transform3D(Basis.IDENTITY, Vector3(0.0, -i * step, i * depth_step)))
	return slots
