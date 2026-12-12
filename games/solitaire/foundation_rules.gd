extends "res://games/solitaire/top_card_rules.gd"
## One suit, from the ace up to the king.

const PlayingCard := preload("res://demo/playing_card.gd")


func can_accept(move: CardMove) -> bool:
	return (
		move.from_zone != move.to_zone
		and move.cards.size() == 1
		and fits(move.cards[0], move.to_zone)
	)


func fits(card: PlayingCard, foundation: CardZone3D) -> bool:
	if foundation.cards.is_empty():
		return card.rank == 1
	var below: PlayingCard = foundation.cards.back()
	return card.suit == below.suit and card.rank == below.rank + 1
