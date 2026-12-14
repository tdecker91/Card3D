#reviewed
@tool
@icon("res://addons/card_table_3d/icons/card_pile_layout.svg")
class_name CardPileLayout
extends CardZoneLayout
## Cards stacked on top of each other. Dropped cards go on top.


func get_slots(cards: Array[CardNode3D]) -> Array[Transform3D]:
	var slots: Array[Transform3D] = []
	for i in cards.size():
		slots.append(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, i * depth_step)))
	return slots


func get_drop_index(_point: Vector3, slots: Array[Transform3D]) -> int:
	return slots.size() - 1
