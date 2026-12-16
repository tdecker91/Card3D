extends CardZoneRules
## Only the top card can be picked up.


func can_drag(card: CardNode3D, zone: CardZone3D) -> bool:
	return card == zone.get_card(-1)
