@tool
@icon("res://addons/card_table_3d/icons/card_zone_rules.svg")
class_name CardZoneRules
extends Resource
## Decides what the player may pick up from a zone and drop on it.
##
## Use the settings for simple cases, and extend this for the rules of your game. Only the player is
## held to these: calls such as [method CardZone3D.add_cards] always go through. Hold settings only,
## as one resource can be shared by several zones.

## The player may pick cards up from here.
@export var allow_drag := true
## The player may drop cards here from other zones.
@export var allow_drop := true
## The player may change the order of the cards.
@export var allow_reorder := true
## The player may drop cards in between the others. If not, dropped cards always go on the end, as
## in a solitaire column.
@export var allow_insert := true
## Most cards the player can fill the zone to. 0 means no limit. Cards that wait for an answer take
## up room in both zones, so that it fits whatever the answer is.
@export_range(0, 100, 1, "or_greater") var capacity := 0


## Returns true if the player may pick [param card] up. If not, it can still be clicked.
func can_drag(_card: CardNode3D, _zone: CardZone3D) -> bool:
	return allow_drag


## Returns the cards to pick up when the player drags [param card]. Extend this to move several
## together. None means that the card has to stay, but [method can_drag] is simpler for that.
func get_dragged_cards(card: CardNode3D, zone: CardZone3D) -> Array[CardNode3D]:
	var cards: Array[CardNode3D] = []
	if can_drag(card, zone):
		cards.append(card)
	return cards


## Asked of the zone the cards are leaving.
func can_release(_move: CardMove) -> bool:
	return true


## Asked of the zone the cards are dropped on, including when they only change order. Asked every
## frame while cards are held over it, so it may depend on anything that changes in your game.
func can_accept(move: CardMove) -> bool:
	if move.from_zone == move.to_zone:
		return allow_reorder
	var count := move.to_zone._count_with_expected() + move.cards.size()
	return allow_drop and (capacity <= 0 or count <= capacity)
