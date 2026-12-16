extends CardZoneRules
## Dropping a card on an enemy attacks it. Its drop mode is TARGET, so the card does not move.

const CreatureCard := preload("res://addons/card_3d/examples/battle/creature_card.gd")


func can_drag(_card: CardNode3D, _zone: CardZone3D) -> bool:
	return false


func can_accept(move: CardMove) -> bool:
	return super(move) and can_hit(move.cards[0], move.target_card)


static func can_hit(card: CreatureCard, enemy: CreatureCard) -> bool:
	return enemy.kind != "wisp" if card.is_spell() else card.is_on_board
