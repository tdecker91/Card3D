extends "res://addons/card_3d/examples/solitaire/top_card_rules.gd"
## One suit, from the ace up to the king.

const PlayingCard := preload("res://addons/card_3d/examples/playing_card.gd")


func can_accept(move: CardMove) -> bool:
	return (
		move.from_zone != move.to_zone
		and move.cards.size() == 1
		and fits(move.cards[0], move.to_zone)
	)


func fits(card: PlayingCard, foundation: CardZone3D) -> bool:
	if foundation.get_card_count() == 0:
		return card.rank == 1
	var below: PlayingCard = foundation.get_card(-1)
	return card.suit == below.suit and card.rank == below.rank + 1
