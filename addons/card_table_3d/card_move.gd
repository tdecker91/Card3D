class_name CardMove
extends RefCounted
## A record of cards changing place. Rules are asked about one before it happens, and signals report
## one after it has happened.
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
## Position of the first card in [member to_zone], counted without the cards that are moving.
var to_index: int = -1
## True if the player dragged the cards. False if code moved them.
var by_player: bool = false
