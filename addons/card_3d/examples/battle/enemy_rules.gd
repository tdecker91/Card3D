extends CardZoneRules
## Dropping a card on an enemy attacks it. The game decides what happens to the card afterwards.

const CreatureCard := preload("res://addons/card_3d/examples/battle/creature_card.gd")


func can_drag(_card: CardNode3D, _zone: CardZone3D) -> bool:
	return false


func can_accept(move: CardMove) -> bool:
	var card: CreatureCard = move.cards[0]
	return move.to_zone.get_card_count() > 0 and can_hit(card, move.to_zone.get_card(0))


static func can_hit(card: CreatureCard, enemy: CreatureCard) -> bool:
	return enemy.kind != "wisp" if card.is_spell() else card.is_on_board
