#reviewed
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
## Position of the first card in [member to_zone], counted without the cards that are moving. In
## [signal CardTable3D.move_requested], moves that still wait count as if they were already made.
var to_index: int = -1
## True if the player dragged the cards. False if code moved them.
var by_player: bool = false

# From the drop until the move is made or refused. See CardTable3D.
var _cards_before: Array[CardNode3D] = []  # what the cards were dropped behind
var _between_zones := Transform3D.IDENTITY  # from the old zone to the new one
var _is_postponed := false  # the game will answer later
