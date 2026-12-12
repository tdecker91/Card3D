extends CardZoneRules
## Dropping a creature on the enemy is an attack. The game sends it back afterwards.

const CreatureCard := preload("res://games/battle/creature_card.gd")


func can_accept(move: CardMove) -> bool:
	var creature: CreatureCard = move.cards[0]
	return creature.can_attack and not move.to_zone.cards.is_empty()
