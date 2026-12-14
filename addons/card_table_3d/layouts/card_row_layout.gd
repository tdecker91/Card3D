#reviewed
@tool
@icon("res://addons/card_table_3d/icons/card_row_layout.svg")
class_name CardRowLayout
extends CardZoneLayout
## Cards side by side, centred. They overlap when they would not fit.

## Cards start to overlap when the row would be wider than this.
@export var max_width := 20.0:
	set(value):
		max_width = value
		emit_changed()
## Space between cards while they all fit.
@export var gap := 0.5:
	set(value):
		gap = value
		emit_changed()


func get_slots(cards: Array[CardNode3D]) -> Array[Transform3D]:
	var slots: Array[Transform3D] = []
	var count := cards.size()
	var width := _widest(cards).x
	var step := width + gap
	if count > 1:
		step = minf(step, maxf(max_width - width, 0.0) / (count - 1))
	for i in count:
		var x := (i - (count - 1) / 2.0) * step
		slots.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.0, i * depth_step)))
	return slots
