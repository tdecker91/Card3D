#reviewed
@tool
@icon("res://addons/card_3d/icons/card_zone_rules.svg")
class_name CardZoneRules
extends Resource
## Decides what the player may pick up from a zone and drop on it.
##
## Use the settings for simple cases, and extend this for the rules of your game. Only the player is
## held to these: calls such as [method CardZone3D.add_cards] always go through. Hold settings only,
## as one resource can be shared by several zones.

## Where dropped cards go.
enum DropMode {
	## In between the others, wherever the player lets go.
	INSERT,
	## Always on the end, as in a solitaire column.
	END,
	## Onto the card under the pointer, as an attack or a spell. Nothing moves: the held cards go
	## back, and [signal CardTable3D.cards_targeted] reports the card in [member CardMove.target_card].
	TARGET,
}

## The player may pick cards up from here.
@export var allow_drag := true
## The player may drop cards here from other zones.
@export var allow_drop := true
## The player may change the order of the cards.
@export var allow_reorder := true
## Where cards dropped here go. See [method get_drop_mode] to choose for each drag.
@export var drop_mode := DropMode.INSERT
## Most cards the player can fill the zone to. 0 means no limit.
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


## Returns where [param move]'s cards would go if dropped here. Extend this when it depends on the
## cards, for example a board that takes creatures in between and aims spells at the creatures on
## it. Asked every frame while cards are held over the zone, before [member CardMove.to_index] and
## [member CardMove.target_card] are known.
func get_drop_mode(_move: CardMove) -> DropMode:
	return drop_mode


## Asked of the zone the cards are dropped on, including when they only change order. Asked every
## frame while cards are held over it, so it may depend on anything that changes in your game. When
## they are aimed at a card, [member CardMove.target_card] is set, and null between cards.
func can_accept(move: CardMove) -> bool:
	if get_drop_mode(move) == DropMode.TARGET:
		return allow_drop and move.target_card != null
	if move.from_zone == move.to_zone:
		return allow_reorder
	var count := move.to_zone._cards.size() + move.cards.size()
	return allow_drop and (capacity <= 0 or count <= capacity)
