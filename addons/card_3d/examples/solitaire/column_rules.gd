extends CardZoneRules
## Build down in alternating colours. A card takes everything on top of it along.

const PlayingCard := preload("res://addons/card_3d/examples/playing_card.gd")


func get_dragged_cards(card: CardNode3D, zone: CardZone3D) -> Array[CardNode3D]:
	if not card.face_up:
		return []
	return zone.get_cards().slice(zone.get_card_index(card))


func can_accept(move: CardMove) -> bool:
	if move.from_zone == move.to_zone:
		return false
	var first: PlayingCard = move.cards[0]
	if move.to_zone.get_card_count() == 0:
		return first.rank == 13
	var below: PlayingCard = move.to_zone.get_card(-1)
	return below.face_up and first.rank == below.rank - 1 and first.is_red() != below.is_red()
