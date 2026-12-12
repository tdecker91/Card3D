extends CardZoneRules
## Creatures on the board can be dragged when they are ready to attack.

const CreatureCard := preload("res://games/battle/creature_card.gd")


func can_drag(card: CardNode3D, _zone: CardZone3D) -> bool:
	var creature: CreatureCard = card
	return creature.can_attack
