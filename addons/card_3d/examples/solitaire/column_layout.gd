@tool
extends CardZoneLayout
## A solitaire column: face-down cards take less room, and a long column squeezes up to fit.

@export var step := 0.8:
	set(value):
		step = value
		emit_changed()
@export var face_down_step := 0.35:
	set(value):
		face_down_step = value
		emit_changed()
## Furthest the last card can be below the first.
@export var max_length := 9.0:
	set(value):
		max_length = value
		emit_changed()


func get_slots(cards: Array[CardNode3D]) -> Array[Transform3D]:
	var heights: PackedFloat32Array = []
	var length := 0.0
	for card in cards:
		heights.append(length)
		length += step if card.face_up else face_down_step

	var squeeze := 1.0
	if not heights.is_empty() and heights[-1] > max_length:
		squeeze = max_length / heights[-1]
	var slots: Array[Transform3D] = []
	for i in cards.size():
		var origin := Vector3(0.0, -heights[i] * squeeze, i * depth_step)
		slots.append(Transform3D(Basis.IDENTITY, origin))
	return slots
