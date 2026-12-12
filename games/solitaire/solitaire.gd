extends Node3D
## Klondike solitaire, drawing one card at a time.
##
## The rules are in the zones' rule resources. This script deals, turns cards over, and remembers
## moves so that they can be undone.

const PlayingCard := preload("res://demo/playing_card.gd")
const FoundationRules := preload("res://games/solitaire/foundation_rules.gd")

var _history: Array[Dictionary] = []

@onready var table: CardTable3D = $Table
@onready var stock: CardZone3D = $Table/Stock
@onready var waste: CardZone3D = $Table/Waste
@onready var foundations: Array[CardZone3D] = [
	$Table/Foundation1, $Table/Foundation2, $Table/Foundation3, $Table/Foundation4
]
@onready var columns: Array[CardZone3D] = [
	$Table/Column1,
	$Table/Column2,
	$Table/Column3,
	$Table/Column4,
	$Table/Column5,
	$Table/Column6,
	$Table/Column7,
]
@onready var camera: Camera3D = $Camera3D
@onready var status: Label = %Status


func _ready() -> void:
	stock.clicked.connect(func(_zone): draw_card())
	table.cards_moved.connect(_on_cards_moved)
	%NewGame.pressed.connect(deal)
	%Undo.pressed.connect(undo)
	%View.toggled.connect(_set_table_view)
	deal()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()


func deal() -> void:
	for zone: CardZone3D in [stock, waste] + foundations + columns:
		zone.clear()
	_history.clear()

	var cards: Array[CardNode3D] = []
	for suit in 4:
		for rank in range(1, 14):
			var card := PlayingCard.new(suit, rank)
			card.face_up = false
			card.hover_lift = Vector3(0.0, 0.15, 0.0)
			card.hover_scale = 1.0
			card.clicked.connect(_send_to_foundation)
			cards.append(card)
	cards.shuffle()
	stock.add_cards(cards)

	for i in columns.size():
		columns[i].add_cards(stock.cards.slice(-i - 1), -1, 0.06)
		columns[i].cards.back().face_up = true
	_update_status()


## Turns over the next card, or the whole pile when there is none left.
func draw_card() -> void:
	if not stock.cards.is_empty():
		var card: CardNode3D = stock.cards.back()
		_remember([card], stock, stock.cards.size() - 1, false)
		card.face_up = true
		waste.add_card(card)
	elif not waste.cards.is_empty():
		var cards := waste.cards
		_remember(cards, waste, 0, true)
		for card in cards:
			card.face_up = false
		cards.reverse()
		stock.add_cards(cards, -1, 0.01)
	_update_status()


func undo() -> void:
	if _history.is_empty() or table.is_dragging():
		return
	var last: Dictionary = _history.pop_back()
	if last.revealed:
		last.revealed.face_up = false
	for card: CardNode3D in last.cards:
		card.face_up = last.was_face_up
	last.from.add_cards(last.cards, last.index)
	_update_status()


func is_won() -> bool:
	return foundations.all(func(zone): return zone.cards.size() == 13)


func _on_cards_moved(move: CardMove) -> void:
	_remember(move.cards, move.from_zone, move.from_indices[0], true)
	_reveal(move.from_zone)
	_update_status()


## A click sends a card up if it fits anywhere.
func _send_to_foundation(card: PlayingCard) -> void:
	var from := card.zone
	if from == stock or foundations.has(from) or card != from.cards.back():
		return
	for foundation in foundations:
		var rules: FoundationRules = foundation.rules
		if rules.fits(card, foundation):
			_remember([card], from, from.cards.size() - 1, true)
			foundation.add_card(card)
			_reveal(from)
			_update_status()
			return


## Turns over the card that was underneath.
func _reveal(zone: CardZone3D) -> void:
	if columns.has(zone) and not zone.cards.is_empty() and not zone.cards.back().face_up:
		zone.cards.back().face_up = true
		_history.back().revealed = zone.cards.back()


func _remember(cards: Array[CardNode3D], from: CardZone3D, index: int, was_face_up: bool) -> void:
	(
		_history
		. append(
			{
				"cards": cards.duplicate(),
				"from": from,
				"index": index,
				"was_face_up": was_face_up,
				"revealed": null,
			}
		)
	)


func _update_status() -> void:
	status.text = "You won!" if is_won() else "Moves: %d" % _history.size()
	%Undo.disabled = _history.is_empty()


func _set_table_view(is_table_view: bool) -> void:
	var view: Marker3D = $TableView if is_table_view else $StraightView
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "transform", view.transform, 0.8)
