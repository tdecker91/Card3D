@tool
extends RefCounted
## The area of a zone that accepts drops and clicks. The zone measures it for the table, and the
## editor draws it, so both use the same rule.


## Measures the drop area on the zone's own XY plane: [member CardZone3D.drop_size] if it is set,
## or else the cards in their slots, grown by [member CardZone3D.drop_margin]. [param empty_size]
## is the size of the area when there are no cards.
static func measure(
	zone: CardZone3D, cards: Array[CardNode3D], slots: Array[Transform3D], empty_size: Vector2
) -> Rect2:
	if zone.drop_size != Vector2.ZERO:
		return Rect2(-zone.drop_size / 2.0, zone.drop_size)

	var rect := Rect2(-empty_size / 2.0, empty_size)
	for i in cards.size():
		var half := cards[i].size / 2.0
		for corner: Vector2 in [-half, half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
			var point: Vector3 = slots[i] * Vector3(corner.x, corner.y, 0.0)
			rect = rect.expand(Vector2(point.x, point.y))
	return rect.grow(zone.drop_margin)
