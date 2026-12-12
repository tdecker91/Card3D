class_name CardZone3D
extends Node3D
## An ordered group of cards: a hand, a pile, a row or a single slot.
##
## [member layout] decides where the cards sit and [member rules] what the player may do with them.
## A zone works on its own from code. Put it anywhere under a [CardTable3D] to let the player hover,
## click and drag the cards.
## [br][br]
## Signals are emitted once a move is completely finished, so it is safe to free or move the cards
## in a handler.

## Cards arrived from elsewhere.
signal cards_added(move: CardMove)
## Cards left, or were freed.
signal cards_removed(move: CardMove)
signal cards_reordered(move: CardMove)
## The player clicked the zone or a card in it. Also emitted when the zone is empty.
signal clicked(zone: CardZone3D)

const _DEFAULT_CARD_SIZE := Vector2(2.5, 3.5)

static var _default_layout: CardZoneLayout
static var _default_rules: CardZoneRules

## Where the cards sit. A [CardRowLayout] if empty.
@export var layout: CardZoneLayout:
	set(value):
		if layout and layout.changed.is_connected(_refresh):
			layout.changed.disconnect(_refresh)
		layout = value
		if layout:
			layout.changed.connect(_refresh)
		_refresh()
## What the player may do here. Everything is allowed if empty.
@export var rules: CardZoneRules

@export_group("Drop area")
## Size of the area that accepts dropped cards and clicks. Zero fits it to the cards.
@export var drop_size := Vector2.ZERO
## Extra space around the cards, when the area is fitted to them.
@export var drop_margin := 0.5

@export_group("Motion")
## Seconds for a card to arrive. 0 moves cards instantly.
@export_range(0.0, 2.0, 0.01, "suffix:s") var settle_time := 0.25
## How far cards overshoot, as a fraction of the distance.
@export_range(0.0, 0.5, 0.01) var bounce := 0.08

## The cards, first to last. This is a copy: change the zone with its methods.
var cards: Array[CardNode3D]:
	get:
		return _cards.duplicate()

var _cards: Array[CardNode3D] = []
var _slots: Array[Transform3D] = []  # where the cards rest when nothing is being dragged
var _shown: Array[CardNode3D] = []  # order displayed during a drag, with gaps for held cards
var _shown_slots: Array[Transform3D] = []
var _is_previewing := false
var _is_dying := false
var _card_size := _DEFAULT_CARD_SIZE
var _table: CardTable3D


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_TREE:
			var node := get_parent()
			while node and not node is CardTable3D:
				node = node.get_parent()
			if node:
				_table = node
				_table.add_zone(self)
		NOTIFICATION_EXIT_TREE:
			if is_instance_valid(_table):
				_table.remove_zone(self)
			_table = null
		NOTIFICATION_PREDELETE:
			_is_dying = true


func add_card(card: CardNode3D, index: int = -1) -> bool:
	return add_cards([card], index)


## Moves cards here from another zone, from anywhere else in the scene, or brand new. Adding cards
## that are already here changes their order.
## [br][br]
## [param index] is the position of the first one, counted without the cards being moved, and -1 is
## the end. [param stagger] is the delay in seconds between one card and the next.
## [br][br]
## A new card appears in its place, unless you give it a transform first. Then it flies in from
## there, in world space.
## [br][br]
## If anything is wrong, reports an error, changes nothing and returns false.
func add_cards(new_cards: Array[CardNode3D], index: int = -1, stagger: float = 0.0) -> bool:
	return _place(new_cards, index, stagger, false)


## Takes cards out of the zone and the scene. They are yours to keep or free.
func remove_cards(old_cards: Array[CardNode3D]) -> bool:
	if not _are_cards_valid(old_cards):
		return false
	for card in old_cards:
		if card._zone != self:
			push_error("CardZone3D: %s is not in %s, so it cannot be removed." % [card.name, name])
			return false
	if old_cards.is_empty():
		return true

	var move := CardMove.new()
	move.cards = old_cards.duplicate()
	move.from_zone = self
	for card in old_cards:
		move.from_indices.append(_cards.find(card))
	for card in old_cards:
		_cards.erase(card)
		card._leave_zone()
	_on_cards_changed()

	cards_removed.emit(move)
	return true


## Removes and frees all the cards.
func clear() -> void:
	var old_cards := cards
	remove_cards(old_cards)
	for card in old_cards:
		if is_instance_valid(card):
			card.queue_free()


## Puts the cards in a new order. Pass all of them, for example a sorted or shuffled [member cards].
func set_order(ordered_cards: Array[CardNode3D]) -> bool:
	if (
		ordered_cards.size() != _cards.size()
		or ordered_cards.any(func(card): return not _cards.has(card))
	):
		push_error("CardZone3D: set_order needs exactly the cards that are in %s." % name)
		return false
	return _place(ordered_cards, 0, 0.0, false)


## Everything that puts cards into a zone ends up here, whether code or the player did it.
func _place(new_cards: Array[CardNode3D], index: int, stagger: float, by_player: bool) -> bool:
	if not _are_cards_valid(new_cards):
		return false
	for card in new_cards:
		if card.is_ancestor_of(self):
			push_error(
				"CardZone3D: %s contains %s, so it cannot be added to it." % [card.name, name]
			)
			return false

	var order: Array[CardNode3D] = _cards.filter(func(card): return not new_cards.has(card))
	if index == -1:
		index = order.size()
	if index < 0 or index > order.size():
		push_error(
			(
				"CardZone3D: index %d is out of range in %s, which has room for 0 to %d."
				% [index, name, order.size()]
			)
		)
		return false
	var moves := _describe_moves(new_cards, index, by_player)
	for i in new_cards.size():
		order.insert(index + i, new_cards[i])
	if order == _cards:
		return true

	# From here on nothing can fail
	var sources: Array[CardZone3D] = []
	for card in new_cards:
		if card._zone and card._zone != self:
			card._zone._cards.erase(card)
			if not sources.has(card._zone):
				sources.append(card._zone)
	_cards = order
	for i in new_cards.size():
		if new_cards[i]._zone != self:
			new_cards[i]._enter_zone(self, i * stagger)
	for source in sources:
		source._on_cards_changed()
	_on_cards_changed()

	for move in moves:
		if move.from_zone == self:
			cards_reordered.emit(move)
			continue
		if is_instance_valid(move.from_zone):
			move.from_zone.cards_removed.emit(move)
		cards_added.emit(move)
	return true


## One move for each run of cards that come from the same place.
func _describe_moves(new_cards: Array[CardNode3D], index: int, by_player: bool) -> Array[CardMove]:
	var moves: Array[CardMove] = []
	for i in new_cards.size():
		var card := new_cards[i]
		if moves.is_empty() or moves.back().from_zone != card._zone:
			var move := CardMove.new()
			move.from_zone = card._zone
			move.to_zone = self
			move.to_index = index + i
			move.by_player = by_player
			moves.append(move)
		moves.back().cards.append(card)
		if card._zone:
			moves.back().from_indices.append(card._zone._cards.find(card))
	return moves


func _are_cards_valid(list: Array[CardNode3D]) -> bool:
	for i in list.size():
		if not is_instance_valid(list[i]) or list[i].is_queued_for_deletion():
			push_error("CardZone3D: card %d in the list does not exist any more." % i)
			return false
		if list.find(list[i]) != i:
			push_error("CardZone3D: %s is in the list twice." % list[i].name)
			return false
	return true


func _get_layout() -> CardZoneLayout:
	if layout:
		return layout
	if not _default_layout:
		_default_layout = CardRowLayout.new()
	return _default_layout


func _get_rules() -> CardZoneRules:
	if rules:
		return rules
	if not _default_rules:
		_default_rules = CardZoneRules.new()
	return _default_rules


func _on_cards_changed() -> void:
	_is_previewing = false
	_refresh()
	if _table:
		_table._on_zone_changed()


## A card was freed or given another parent without asking.
func _on_card_lost(card: CardNode3D) -> void:
	if _is_dying or is_queued_for_deletion():
		return

	var move := CardMove.new()
	move.from_zone = self
	move.from_indices.append(_cards.find(card))
	if not card.is_queued_for_deletion():
		move.cards.append(card)
	_cards.erase(card)
	_on_cards_changed()
	_report_lost.call_deferred(move)  # the scene tree is busy right now


func _report_lost(move: CardMove) -> void:
	move.cards = move.cards.filter(is_instance_valid)
	cards_removed.emit(move)


## Shows another order without changing the zone. Held cards in it leave a gap.
func _preview(order: Array[CardNode3D]) -> void:
	if _is_previewing and order == _shown:
		return
	_is_previewing = true
	_shown = order
	_refresh()


func _end_preview() -> void:
	if _is_previewing:
		_is_previewing = false
		_refresh()


func _refresh() -> void:
	if not _cards.is_empty():
		_card_size = _cards[0].size
	_slots = _get_slots_for(_cards)

	var order := _cards
	var slots := _slots
	if _is_previewing:
		_shown_slots = _get_slots_for(_shown)
		order = _shown
		slots = _shown_slots
	for i in order.size():
		if order[i]._zone == self:
			order[i]._set_target(slots[i])


func _get_slots_for(order: Array[CardNode3D]) -> Array[Transform3D]:
	var slots := _get_layout().get_slots(order)
	if slots.size() != order.size():
		push_error(
			(
				"CardZone3D: the layout of %s returned %d slots for %d cards."
				% [name, slots.size(), order.size()]
			)
		)
		slots.resize(order.size())
	return slots


## The area that accepts drops and clicks, on the zone's own XY plane. Includes the gap shown for a
## drag, so that it does not close when the pointer moves into it.
func _get_drop_rect() -> Rect2:
	if drop_size != Vector2.ZERO:
		return Rect2(-drop_size / 2.0, drop_size)

	var rect := Rect2(-_card_size / 2.0, _card_size)
	rect = _expand_rect(rect, _cards, _slots)
	if _is_previewing:
		rect = _expand_rect(rect, _shown, _shown_slots)
	return rect.grow(drop_margin)


static func _expand_rect(rect: Rect2, order: Array[CardNode3D], slots: Array[Transform3D]) -> Rect2:
	for i in order.size():
		var half := order[i].size / 2.0
		for corner: Vector2 in [-half, half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
			var point: Vector3 = slots[i] * Vector3(corner.x, corner.y, 0.0)
			rect = rect.expand(Vector2(point.x, point.y))
	return rect
