@tool
@icon("res://addons/card_3d/icons/card_zone_3d.svg")
class_name CardZone3D
extends Node3D
## An ordered group of cards: a hand, a pile, a row or a single slot.
##
## [member layout] decides where the cards sit and [member rules] what the player may do with them.
## Cards placed inside a zone in the editor are in it when the game starts, in the same order.
## [br][br]
## A zone works on its own from code. Put it anywhere under a [CardTable3D] to let the player hover,
## click and drag the cards.

## Cards arrived from elsewhere.
signal cards_added(move: CardMove)
## Cards left, or were freed.
signal cards_removed(move: CardMove)
## Cards changed their order inside the zone.
signal cards_reordered(move: CardMove)
## The player clicked the zone or a card in it. Also emitted when the zone is empty.
signal clicked(zone: CardZone3D)

const ZoneEditor := preload("res://addons/card_3d/internal/zone_editor.gd")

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
		update_configuration_warnings()
		_refresh()

## Rules for adding/removing cards in this zone
@export var rules: CardZoneRules

## Size of the cards you are going to use. Used to calculate
##   the drop area of an empty zone
##   the outlines in the editor.
@export var card_size := Vector2(2.5, 3.5):
	set(value):
		card_size = value
		_on_setting_changed()

@export_group("Drop area")
## Size of the area that accepts dropped cards and clicks. Zero fits it to the cards.
@export var drop_size := Vector2.ZERO:
	set(value):
		drop_size = value
		_on_setting_changed()
## Extra space around the cards, when the area is fitted to them.
@export var drop_margin := 0.5:
	set(value):
		drop_margin = value
		_on_setting_changed()

@export_group("Motion")
## Seconds for a card to arrive. 0 moves cards instantly.
@export_range(0.0, 2.0, 0.01, "suffix:s") var settle_time := 0.25
## How far cards overshoot, as a fraction of the distance.
@export_range(0.0, 0.5, 0.01) var bounce := 0.08

@export_group("Editor")
## How many card outlines to show in the editor
@export_range(0, 20, 1, "or_greater") var preview_count := 5:
	set(value):
		preview_count = maxi(value, 0)
		_on_setting_changed()

var _cards: Array[CardNode3D] = []
var _slots: Array[Transform3D] = []  # where each card in _cards rests
var _shown: Array[CardNode3D] = []  # order displayed during a drag, with gaps for held cards
var _shown_slots: Array[Transform3D] = []
var _is_previewing := false
var _is_dying := false
var _last_card_size := Vector2.ZERO  # so that the drop area fits once the zone is empty again
var _table: CardTable3D
var _editor: ZoneEditor  # warnings and outlines, in the editor only


func _notification(what: int) -> void:
	if Engine.is_editor_hint():
		_get_editor().on_notification(what)
		return

	match what:
		NOTIFICATION_ENTER_TREE:
			var above := _find_table()
			if above and not is_instance_valid(_table):  # or add_zone() has chosen another
				above.add_zone(self)
		NOTIFICATION_READY:
			_adopt_cards()
		NOTIFICATION_EXIT_TREE:
			if is_instance_valid(_table):
				_table.remove_zone(self)
			_table = null
		NOTIFICATION_PREDELETE:
			_is_dying = true
			if is_instance_valid(_table):  # it was never in the scene
				_table.remove_zone(self)


func _get_configuration_warnings() -> PackedStringArray:
	return _get_editor().get_warnings()


## The card at [param index], counted from the first. A negative index counts back from the last, so
## -1 is the last card. Reports an error and returns null if there is no card there.
func get_card(index: int) -> CardNode3D:
	var count := _cards.size()
	if index < -count or index >= count:
		push_error(
			"CardZone3D: index %d is out of range in %s, which has %d cards." % [index, name, count]
		)
		return null
	return _cards[index]


## How many cards are in the zone.
func get_card_count() -> int:
	return _cards.size()


## Where [param card] is in this zone, counted from the first. -1 if it is not here.
func get_card_index(card: CardNode3D) -> int:
	return _cards.find(card)


## A copy of the list of cards, first to last
func get_cards() -> Array[CardNode3D]:
	return _cards.duplicate()


## Adds one card. See [method add_cards].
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
func add_cards(cards: Array[CardNode3D], index: int = -1, stagger: float = 0.0) -> bool:
	return _place(cards, index, stagger, false)


## Takes cards out of the zone and the scene. They are yours to keep or free.
func remove_cards(cards: Array[CardNode3D]) -> bool:
	if not _are_cards_valid(cards):
		return false
	for card in cards:
		if card._zone != self:
			push_error("CardZone3D: %s is not in %s, so it cannot be removed." % [card.name, name])
			return false
	if cards.is_empty():
		return true

	var move := CardMove.new()
	move.cards = cards.duplicate()
	move.from_zone = self
	for card in cards:
		move.from_indices.append(_cards.find(card))
	for card in cards:
		_cards.erase(card)
		card._leave_zone()
	_on_cards_changed()

	cards_removed.emit(move)
	return true


## Removes and frees all the cards.
func clear() -> void:
	var cards := get_cards()
	remove_cards(cards)
	for card in cards:
		if is_instance_valid(card):
			card.queue_free()


## Puts the cards in a new order. Pass all of them, for example a sorted or shuffled
## [method get_cards].
func set_order(ordered_cards: Array[CardNode3D]) -> bool:
	if (
		ordered_cards.size() != _cards.size()
		or ordered_cards.any(func(card): return not _cards.has(card))
	):
		push_error("CardZone3D: set_order needs exactly the cards that are in %s." % name)
		return false
	return _place(ordered_cards, 0, 0.0, false)


## Everything that puts cards into a zone ends up here, whether code or the player did it.
func _place(cards: Array[CardNode3D], index: int, stagger: float, by_player: bool) -> bool:
	# Check
	if not _are_cards_valid(cards):
		return false
	for card in cards:
		if card.is_ancestor_of(self):
			push_error(
				"CardZone3D: %s contains %s, so it cannot be added to it." % [card.name, name]
			)
			return false

	var room := _order_without(cards).size()
	if index == -1:
		index = room
	if index < 0 or index > room:
		push_error(
			(
				"CardZone3D: index %d is out of range in %s, which has room for 0 to %d."
				% [index, name, room]
			)
		)
		return false

	# Plan
	var moves := _describe_moves(cards, index, by_player)
	var order := _order_with(cards, index)
	if order == _cards:
		return true

	# Commit. From here on nothing can fail
	var sources := _take_from_other_zones(cards)
	_cards = order
	for i in cards.size():
		if cards[i]._zone != self:
			cards[i]._enter_zone(self, i * stagger)
		_sort_child(index + i, cards.size())
	for source in sources:
		source._on_cards_changed()
	_on_cards_changed()

	# Report
	_emit_moves(moves)
	return true


## The cards without [param cards], in order.
func _order_without(cards: Array[CardNode3D]) -> Array[CardNode3D]:
	return _cards.filter(func(card): return not cards.has(card))


## The order if [param cards] were moved to [param index], which is counted without them.
func _order_with(cards: Array[CardNode3D], index: int) -> Array[CardNode3D]:
	var order := _order_without(cards)
	for i in cards.size():
		order.insert(index + i, cards[i])
	return order


## Takes [param cards] out of the lists of the zones they are in, other than this one. Returns those
## zones.
func _take_from_other_zones(cards: Array[CardNode3D]) -> Array[CardZone3D]:
	var sources: Array[CardZone3D] = []
	for card in cards:
		if card._zone and card._zone != self:
			card._zone._cards.erase(card)
			if not sources.has(card._zone):
				sources.append(card._zone)
	return sources


## Tells everyone about [param moves], once the zones are up to date.
func _emit_moves(moves: Array[CardMove]) -> void:
	for move in moves:
		if move.from_zone == self:
			cards_reordered.emit(move)
			continue
		if is_instance_valid(move.from_zone):
			move.from_zone.cards_removed.emit(move)
		cards_added.emit(move)


## Keeps child nodes in the order of the cards, so that a copy or a saved scene has it too.
func _sort_child(index: int, count: int) -> void:
	var card := _cards[index]
	var at := card.get_index()
	if index > 0:
		var before := _cards[index - 1].get_index()
		move_child(card, before if at < before else before + 1)
	elif count < _cards.size():
		var after := _cards[count].get_index()
		move_child(card, after - 1 if at < after else after)


## One move for each run of cards that come from the same place.
func _describe_moves(cards: Array[CardNode3D], index: int, by_player: bool) -> Array[CardMove]:
	var moves: Array[CardMove] = []
	for i in cards.size():
		var card := cards[i]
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


func _find_table() -> CardTable3D:
	var node := get_parent()
	while node and not node is CardTable3D:
		node = node.get_parent()
	return node


## Takes in the cards that were placed here in the editor.
func _adopt_cards() -> void:
	var placed := _get_placed_cards().filter(func(card): return card._zone == null)
	if not placed.is_empty():
		add_cards(placed)


func _get_placed_cards() -> Array[CardNode3D]:
	var result: Array[CardNode3D] = []
	for child in get_children():
		if child is CardNode3D:
			result.append(child)
	return result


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


func _on_card_resized(card: CardNode3D) -> void:
	_refresh()
	if not _table:
		return
	for zone in _table._zones:  # it may be shown elsewhere, by a drag
		if zone != self and zone._is_previewing and zone._shown.has(card):
			zone._refresh()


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
	if Engine.is_editor_hint():
		_get_editor().on_changed()
		return

	if not _cards.is_empty():
		_last_card_size = _cards[0].size
	_slots = _get_slots_for(_cards)

	var order := _cards
	var slots := _slots
	if _is_previewing:
		_shown_slots = _get_slots_for(_shown)
		order = _shown
		slots = _shown_slots
	for i in order.size():
		var card := order[i]
		if card._zone == self:  # held cards from other zones only leave a gap
			card._set_target(slots[i])


## Where a card rests in this zone.
func _get_slot(card: CardNode3D) -> Transform3D:
	return _slots[_cards.find(card)]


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

	var empty_size := _last_card_size if _last_card_size != Vector2.ZERO else card_size
	var rect := Rect2(-empty_size / 2.0, empty_size)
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


func _on_setting_changed() -> void:
	if Engine.is_editor_hint():
		_get_editor().on_changed()


func _get_editor() -> ZoneEditor:
	if not _editor:
		_editor = ZoneEditor.new(self)
	return _editor
