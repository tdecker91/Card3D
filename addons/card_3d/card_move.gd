#reviewed
class_name CardMove
extends RefCounted
## A record of cards changing place, or of cards aimed at a card. Rules are asked about one before
## it happens, and signals report one after it has happened.
##
## It holds enough to undo the move, replay it, or send it to another player.

## The cards that move, in order.
var cards: Array[CardNode3D] = []
## Where they came from. Null if they were not in a zone.
var from_zone: CardZone3D
## The position each card had in [member from_zone] before the move.
var from_indices: PackedInt32Array = []
## Where they are going. Null if they leave play.
var to_zone: CardZone3D
## Position of the first card in [member to_zone], counted without the cards that are moving. -1
## when they are aimed at a card.
var to_index: int = -1
## The card the player dropped the cards on, in a zone whose drop mode is
## [constant CardZoneRules.TARGET]. The cards stay where they were. Null for a real move.
var target_card: CardNode3D:
	set(value):
		target_card = value
		_is_aimed = value != null
## True if the player dragged the cards. False if code moved them.
var by_player: bool = false

var _is_aimed := false  # kept apart from target_card, which reads as null once the card is freed


## Puts the cards back where they came from, for a move the game takes back, such as one a server
## refused. As with any move made by code, the rules are not asked and the cards fly.
## [br][br]
## Cards that were freed, or that are no longer where this move put them, are left alone. Returns
## false if any card was left alone.
func undo() -> bool:
	if _is_aimed:
		return true  # nothing moved
	if not is_instance_valid(from_zone) or from_zone.is_queued_for_deletion():
		return false
	# Lowest place first, so that each card finds the neighbours it had
	var order := range(cards.size())
	order.sort_custom(func(a, b): return from_indices[a] < from_indices[b])
	var is_complete := true
	for i in order:
		var card := cards[i]
		if not is_instance_valid(card) or card.is_queued_for_deletion() or card._zone != to_zone:
			is_complete = false
			continue
		var room := from_zone._cards.size() - int(card._zone == from_zone)
		from_zone.add_card(card, mini(from_indices[i], room))
	return is_complete
