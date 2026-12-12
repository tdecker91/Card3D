extends Node3D
## A place to try how the cards feel. The sliders change the library's own settings while you play.

const PlayingCard := preload("res://demo/playing_card.gd")

@onready var table: CardTable3D = $Table
@onready var hand: CardZone3D = $Table/Hand
@onready var deck: CardZone3D = $Table/Deck
@onready var row: CardZone3D = $Table/Row
@onready var discard: CardZone3D = $Table/Discard
@onready var columns: Array[CardZone3D] = [$Table/Column1, $Table/Column2]
@onready var settings: VBoxContainer = %Settings
@onready var status: Label = %Status


func _ready() -> void:
	_add_cards()
	_add_sliders()

	deck.clicked.connect(func(_zone): deal(5))
	%Deal.pressed.connect(deal.bind(5))
	%Sort.pressed.connect(sort_hand)
	%Gather.pressed.connect(gather)
	table.cards_moved.connect(
		func(move: CardMove): _say("Moved %d to %s" % [move.cards.size(), move.to_zone.name])
	)
	table.drop_rejected.connect(func(move: CardMove): _say("%s said no" % move.to_zone.name))
	deal(7)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()


func deal(count: int) -> void:
	var cards := deck.cards.slice(-count)
	if cards.is_empty():
		gather()
		return
	cards.reverse()  # the top card goes first
	hand.add_cards(cards, -1, 0.08)
	for card in cards:
		card.face_up = true


func sort_hand() -> void:
	var cards := hand.cards
	cards.sort_custom(
		func(a: PlayingCard, b: PlayingCard): return a.suit * 13 + a.rank < b.suit * 13 + b.rank
	)
	hand.set_order(cards)


## Puts everything but the columns back in the deck, shuffled.
func gather() -> void:
	for zone: CardZone3D in [hand, row, discard]:
		var cards := zone.cards
		for card in cards:
			card.face_up = false
		deck.add_cards(cards, -1, 0.02)
	var shuffled := deck.cards
	shuffled.shuffle()
	deck.set_order(shuffled)


func _add_cards() -> void:
	# Two columns with a move to make: the black jack and what is on it go on the red queen
	var taken := {}
	for column: Array in [[0, 3, 13], [0, 2, 12], [0, 3, 11], [0, 2, 10], [1, 0, 13], [1, 1, 12]]:
		columns[column[0]].add_card(_make_card(column[1], column[2]))
		taken[Vector2i(column[1], column[2])] = true

	var cards: Array[CardNode3D] = []
	for suit in 4:
		for rank in range(1, 14):
			if not taken.has(Vector2i(suit, rank)):
				var card := _make_card(suit, rank)
				card.face_up = false
				cards.append(card)
	cards.shuffle()
	deck.add_cards(cards)


func _make_card(suit: int, rank: int) -> CardNode3D:
	var card := PlayingCard.new(suit, rank)
	card.clicked.connect(func(_card): _say("Clicked " + card.name))
	return card


func _add_sliders() -> void:
	_add_slider("Settle time (s)", 0.05, 1.0, hand.settle_time, _set_on_zones.bind("settle_time"))
	_add_slider("Bounce", 0.0, 0.4, hand.bounce, _set_on_zones.bind("bounce"))
	_add_slider("Drag height", 0.0, 4.0, table.drag_height, _set_on_table.bind("drag_height"))
	_add_slider("Tilt", -4.0, 4.0, table.tilt, _set_on_table.bind("tilt"))
	_add_slider(
		"Drag threshold (px)", 0.0, 40.0, table.drag_threshold, _set_on_table.bind("drag_threshold")
	)
	_add_slider("Hover lift", 0.0, 2.0, 0.7, _set_hover_lift)


func _add_slider(title: String, low: float, high: float, value: float, on_change: Callable) -> void:
	var label := Label.new()
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01
	slider.value = value
	label.text = "%s: %.2f" % [title, value]
	slider.value_changed.connect(
		func(new_value: float):
			label.text = "%s: %.2f" % [title, new_value]
			on_change.call(new_value)
	)
	settings.add_child(label)
	settings.add_child(slider)


func _set_on_zones(value: float, property: String) -> void:
	for zone: CardZone3D in [hand, deck, row, discard, columns[0], columns[1]]:
		zone.set(property, value)


func _set_on_table(value: float, property: String) -> void:
	table.set(property, value)


func _set_hover_lift(value: float) -> void:
	for zone: CardZone3D in [hand, deck, row, discard, columns[0], columns[1]]:
		for card in zone.cards:
			card.hover_lift.y = value


func _say(text: String) -> void:
	status.text = text
