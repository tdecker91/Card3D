extends "res://addons/card_3d/examples/battle/ready_rules.gd"
## The player's side of the board. Creatures come from the hand, and spells never stay here.


func can_accept(move: CardMove) -> bool:
	var card: CreatureCard = move.cards[0]
	return super(move) and not card.is_spell()
