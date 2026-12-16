extends CardZoneRules
## The same suit or the same rank, on your turn. The server checks it again.

const NetCard := preload("res://games/online/net_card.gd")
const PretendServer := preload("res://games/online/pretend_server.gd")

var is_my_turn := false


func can_drag(_card: CardNode3D, _zone: CardZone3D) -> bool:
	return false


func can_accept(move: CardMove) -> bool:
	var card: NetCard = move.cards[0]
	var top: NetCard = move.to_zone.get_card(-1)
	return is_my_turn and PretendServer.fits(card.id, top.id)
