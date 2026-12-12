extends Node3D
## The smallest complete example: a deck, a hand, and cards on a table. Start reading here.
##
## The scene holds the setup: a [CardTable3D] with three [CardZone3D]s below it. Dragging between
## them needs no code. This script only says what clicks and buttons do.
## [br][br]
## Arrow keys work too: down draws, up plays a random card, left gathers, right changes the layouts.

const PlayingCard := preload("res://demo/playing_card.gd")

var _arrangement := 0

@onready var table: CardTable3D = $Table
@onready var deck: CardZone3D = $Table/Deck
@onready var hand: CardZone3D = $Table/Hand
@onready var played: CardZone3D = $Table/Played


func _ready() -> void:
	for suit in 4:
		for rank in range(1, 14):
			var card := PlayingCard.new(suit, rank)
			card.clicked.connect(_on_card_clicked)
			deck.add_card(card)
	gather()

	deck.clicked.connect(func(_zone): draw_card())
	%Draw.pressed.connect(draw_card)
	%Play.pressed.connect(play_random_card)
	%Layouts.pressed.connect(change_layouts)
	%Gather.pressed.connect(gather)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()
	elif event.is_action_pressed("ui_down"):
		draw_card()
	elif event.is_action_pressed("ui_up"):
		play_random_card()
	elif event.is_action_pressed("ui_left"):
		gather()
	elif event.is_action_pressed("ui_right"):
		change_layouts()


## Adding a card to a zone takes it out of the one it was in, and it flies there by itself.
func draw_card() -> void:
	if deck.cards.is_empty():
		return
	var card: CardNode3D = deck.cards.back()
	card.face_up = true
	hand.add_card(card)


func play_random_card() -> void:
	if not hand.cards.is_empty():
		played.add_card(hand.cards.pick_random())


## Puts every card back in the deck, face down and shuffled.
func gather() -> void:
	var cards := deck.cards + hand.cards + played.cards
	for card in cards:
		card.face_up = false
	cards.shuffle()
	deck.add_cards(cards)


## A zone can change its layout at any time. This goes through all four combinations.
func change_layouts() -> void:
	_arrangement = (_arrangement + 1) % 4
	hand.layout = CardRowLayout.new() if _arrangement % 2 == 1 else CardFanLayout.new()
	played.layout = CardPileLayout.new() if _arrangement >= 2 else CardRowLayout.new()


## A click plays a card from the hand, or takes it back from the table.
func _on_card_clicked(card: CardNode3D) -> void:
	if card.zone == hand:
		played.add_card(card)
	elif card.zone == played:
		hand.add_card(card)
