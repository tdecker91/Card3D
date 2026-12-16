extends CardZoneRules
## Solitaire columns: take a card and all that is on it. Build down in alternating colours.

const PlayingCard := preload("res://addons/card_3d/examples/playing_card.gd")


func get_dragged_cards(card: CardNode3D, zone: CardZone3D) -> Array[CardNode3D]:
	return zone.get_cards().slice(zone.get_card_index(card))


func can_accept(move: CardMove) -> bool:
	if move.from_zone == move.to_zone:
		return false
	if move.to_zone.get_card_count() == 0:
		return true
	var below: PlayingCard = move.to_zone.get_card(-1)
	var first: PlayingCard = move.cards[0]
	return first.rank == below.rank - 1 and first.is_red() != below.is_red()
