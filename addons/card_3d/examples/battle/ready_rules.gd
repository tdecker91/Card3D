extends CardZoneRules
## The player may only drag cards that are ready: affordable in the hand, rested on the board.

const CreatureCard := preload("res://addons/card_3d/examples/battle/creature_card.gd")


func can_drag(card: CardNode3D, _zone: CardZone3D) -> bool:
	var creature: CreatureCard = card
	return creature.is_ready
