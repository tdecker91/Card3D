extends Node3D
## A turn-based card game where a server decides. Match the suit or the rank, or draw a card.
## Whoever has no cards left wins. It is Crazy Eights without the special eights.
##
## The scene never changes the game by itself: it asks the server, and shows what the server says.
## The switch compares two ways to show your own move while the answer is on its way:
## [br]- Ask first: the card waits on the pile, and the move is made when the server agrees.
## [br]- Act first: the move is made at once, and undone if the server refuses.

const NetCard := preload("res://games/online/net_card.gd")
const PretendServer := preload("res://games/online/pretend_server.gd")

var is_my_turn := false
var is_over := false

var _asked: Dictionary[int, CardMove] = {}  # moves the server has not answered yet
var _next_id := 0
var _is_drawing := false

@onready var server: PretendServer = $PretendServer
@onready var table: CardTable3D = $Table
@onready var hand: CardZone3D = $Table/Hand
@onready var other_hand: CardZone3D = $Table/OtherHand
@onready var deck: CardZone3D = $Table/Deck
@onready var discard: CardZone3D = $Table/Discard
@onready var status: Label = %Status
@onready var hint: Label = %Hint


func _ready() -> void:
	server.received.connect(_on_received)
	table.move_requested.connect(_on_move_requested)
	table.cards_moved.connect(_on_cards_moved)
	deck.clicked.connect(func(_zone): draw_card())
	%NewGame.pressed.connect(start)
	%AskFirst.toggled.connect(_set_ask_first)
	%ShowRules.toggled.connect(func(value): %RulesText.visible = value)
	%Delay.value_changed.connect(_set_delay)
	%Refuse.value_changed.connect(_set_refuse_chance)
	_set_ask_first(%AskFirst.button_pressed)
	_set_delay(%Delay.value)
	_set_refuse_chance(%Refuse.value)
	start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()


func start() -> void:
	status.text = "Connecting..."
	server.send({"type": "start"})


func draw_card() -> void:
	if not is_my_turn or _is_drawing or not _asked.is_empty():
		return
	_is_drawing = true
	status.text = "Asking for a card..."
	server.send({"type": "draw"})


## Ask first: nothing has changed yet, and the card waits on the pile.
func _on_move_requested(move: CardMove) -> void:
	if move.from_zone == move.to_zone:
		table.confirm_move(move)  # how you sort your own hand is nobody else's business
	else:
		_ask_to_play(move)


## Act first: the card is already on the pile.
func _on_cards_moved(move: CardMove) -> void:
	if move.to_zone == discard and not table.confirm_moves:
		_ask_to_play(move)


func _ask_to_play(move: CardMove) -> void:
	var card: NetCard = move.cards[0]
	var id := _next_id
	_next_id += 1
	_asked[id] = move
	card.is_asking = true
	_set_my_turn(false)  # one move a turn
	status.text = "Waiting for the server..."
	server.send({"type": "play", "card": card.id, "id": id})


func _on_received(message: Dictionary) -> void:
	match message.type:
		"started":
			_show_start(message)
		"played":
			if message.player == 0:
				_finish_my_move(message.id)
			else:
				_show_other_play(message.card, message.index)
		"drew":
			_show_draw(message.player, message.card)
		"refused":
			_undo_my_move(message.id)
			_is_drawing = false
			_set_my_turn(true)
			status.text = "%s. Try again" % message.reason
		"turn":
			_set_my_turn(message.player == 0)
			status.text = _describe_turn()
		"over":
			is_over = true
			_set_my_turn(false)
			status.text = "You won!" if message.winner == 0 else "The other player won"


func _finish_my_move(id: int) -> void:
	var move := _asked[id]
	_asked.erase(id)
	move.cards[0].is_asking = false
	if move.from_zone == hand and not discard.cards.has(move.cards[0]):
		table.confirm_move(move, -1)


func _undo_my_move(id: int) -> void:
	if not _asked.has(id):
		return
	var move := _asked[id]
	_asked.erase(id)
	move.cards[0].is_asking = false
	if discard.cards.has(move.cards[0]):
		hand.add_cards(move.cards, mini(move.from_indices[0], hand.cards.size()))
	else:
		table.reject_move(move)


func _show_start(message: Dictionary) -> void:
	table.cancel_drag()
	for zone: CardZone3D in [hand, other_hand, deck, discard]:
		zone.clear()
	_asked.clear()
	_is_drawing = false
	is_over = false

	var count: int = message.deck_count + message.other_count + message.hand.size()
	var cards: Array[CardNode3D] = []
	for i in count:
		cards.append(NetCard.new())
	deck.add_cards(cards)
	discard.add_card(NetCard.new(message.discard))
	var mine := deck.cards.slice(-message.hand.size())
	for i in mine.size():
		mine[i].reveal(message.hand[i])
	hand.add_cards(mine, -1, 0.1)
	other_hand.add_cards(deck.cards.slice(-message.other_count), -1, 0.1)
	_set_my_turn(true)
	status.text = _describe_turn()


func _show_draw(player: int, card_id: int) -> void:
	var card: NetCard = deck.cards.back()
	if player == 0:
		_is_drawing = false
		card.reveal(card_id)
	(hand if player == 0 else other_hand).add_card(card)


func _show_other_play(card_id: int, index: int) -> void:
	var card: NetCard = other_hand.cards[index]
	card.reveal(card_id)
	discard.add_card(card)


## Says what can be played now.
func _describe_turn() -> String:
	if not is_my_turn:
		return "The other player is thinking..."
	var top: NetCard = discard.cards.back()
	var suit := NetCard.SUITS[top.id / 13]
	if hand.cards.any(func(card): return PretendServer.fits(card.id, top.id)):
		return "Your turn: play %s or any %s, or draw" % [suit, NetCard.NAMES[top.id % 13]]
	return "Your turn: nothing fits, so click the deck"


func _set_my_turn(value: bool) -> void:
	is_my_turn = value
	discard.rules.is_my_turn = value


func _set_ask_first(value: bool) -> void:
	table.confirm_moves = value
	hint.text = (
		"The card waits on the pile until the server agrees."
		if value
		else "The move is made at once, and undone if the server refuses."
	)


func _set_delay(value: float) -> void:
	server.delay = value
	%DelayLabel.text = "Server delay: %.1f s" % value


func _set_refuse_chance(value: float) -> void:
	server.refuse_chance = value / 100.0
	%RefuseLabel.text = "Server refuses: %d%%" % value
