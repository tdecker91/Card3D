extends Node3D
## Klondike solitaire, drawing one card at a time.
##
## The rules are in the zones' rule resources. This script deals, turns cards over, and remembers
## moves so that they can be undone.

const PlayingCard := preload("res://addons/card_3d/examples/playing_card.gd")
const FoundationRules := preload("res://addons/card_3d/examples/solitaire/foundation_rules.gd")
const WinAnimation := preload("res://addons/card_3d/examples/solitaire/win_animation.gd")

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
@onready var win_animation: WinAnimation = $WinAnimation
@onready var status: Label = %Status


func _ready() -> void:
	stock.clicked.connect(func(_zone): draw_card())
	table.cards_moved.connect(_on_cards_moved)
	%NewGame.pressed.connect(deal)
	%Undo.pressed.connect(undo)
	%Win.pressed.connect(win)
	%View.toggled.connect(_set_table_view)
	deal()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()


func deal() -> void:
	win_animation.stop()
	table.cancel_drag()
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
		columns[i].add_cards(stock.get_cards().slice(-i - 1), -1, 0.06)
		columns[i].get_card(-1).face_up = true
	_update_status()


## Turns over the next card, or the whole pile when there is none left.
func draw_card() -> void:
	if stock.get_card_count() > 0:
		var card: CardNode3D = stock.get_card(-1)
		_remember([card], stock, stock.get_card_count() - 1, false)
		card.face_up = true
		waste.add_card(card)
	elif waste.get_card_count() > 0:
		var cards := waste.get_cards()
		_remember(cards, waste, 0, true)
		for card in cards:
			card.face_up = false
		cards.reverse()
		stock.add_cards(cards, -1, 0.01)
	_update_status()


func undo() -> void:
	if _history.is_empty() or table.is_dragging():
		return
	win_animation.stop()
	var last: Dictionary = _history.pop_back()
	if last.revealed:
		last.revealed.face_up = false
	for card: CardNode3D in last.cards:
		card.face_up = last.was_face_up
	last.from.add_cards(last.cards, last.index)
	_update_status()


## Cheats, to show the ending: every card goes to its foundation.
func win() -> void:
	if is_won():
		win_animation.play(foundations)
		return
	table.cancel_drag()
	var by_suit: Array[Array] = [[], [], [], []]
	for zone: CardZone3D in [stock, waste] + foundations + columns:
		for card: PlayingCard in zone.get_cards():
			by_suit[card.suit].append(card)
	for suit in 4:
		var cards: Array[CardNode3D] = []
		cards.assign(by_suit[suit])
		cards.sort_custom(func(a: PlayingCard, b: PlayingCard): return a.rank < b.rank)
		for card in cards:
			card.face_up = true
		foundations[suit].add_cards(cards, -1, 0.04)
	_history.clear()
	_update_status()
	_celebrate()


func is_won() -> bool:
	return foundations.all(func(zone): return zone.get_card_count() == 13)


func _on_cards_moved(move: CardMove) -> void:
	_remember(move.cards, move.from_zone, move.from_indices[0], true)
	_after_move(move.from_zone)


## A click sends the top card of a column or the waste up, if it fits.
func _send_to_foundation(card: PlayingCard) -> void:
	var from := card.zone
	if from == stock or foundations.has(from) or card != from.get_card(-1):
		return
	for foundation in foundations:
		var rules: FoundationRules = foundation.rules
		if rules.fits(card, foundation):
			_remember([card], from, from.get_card_count() - 1, true)
			foundation.add_card(card)
			_after_move(from)
			return


## Turns over the card left on top of a column, and ends the game if that was the last move.
func _after_move(from: CardZone3D) -> void:
	if columns.has(from) and from.get_card_count() > 0 and not from.get_card(-1).face_up:
		var top := from.get_card(-1)
		top.face_up = true
		_history.back().revealed = top
	_update_status()
	_celebrate()


func _remember(cards: Array[CardNode3D], from: CardZone3D, index: int, was_face_up: bool) -> void:
	var entry := {
		"cards": cards.duplicate(),
		"from": from,
		"index": index,
		"was_face_up": was_face_up,
		"revealed": null,
	}
	_history.append(entry)


func _update_status() -> void:
	status.text = "You won!" if is_won() else "Moves: %d" % _history.size()
	%Undo.disabled = _history.is_empty()


## Plays the win animation once the last card has landed.
func _celebrate() -> void:
	if not is_won():
		return
	await get_tree().create_timer(0.9).timeout
	if is_won() and not win_animation.is_playing:
		win_animation.play(foundations)


func _set_table_view(is_table_view: bool) -> void:
	var view: Marker3D = $TableView if is_table_view else $StraightView
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "transform", view.transform, 0.8)
