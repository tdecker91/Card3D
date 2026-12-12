extends CardZoneRules
## Dropping a card on an enemy attacks it. The game decides what happens to the card afterwards.

const CreatureCard := preload("res://games/battle/creature_card.gd")


func can_drag(_card: CardNode3D, _zone: CardZone3D) -> bool:
	return false


func can_accept(move: CardMove) -> bool:
	var card: CreatureCard = move.cards[0]
	return not move.to_zone.cards.is_empty() and (card.is_spell() or card.is_on_board)
