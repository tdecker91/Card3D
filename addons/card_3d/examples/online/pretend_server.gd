extends Node
## A card game server without a network, with the other player built in.
##
## It knows every card. The game only talks to it through [method send] and [signal received], with
## plain data that could go over a real connection, and both take a while. To go online, put this on
## another computer and send the same dictionaries with Godot's multiplayer.
## [br][br]
## A card is a number from 0 to 51: suit * 13 + rank - 1. Player 0 is you and player 1 the other.

signal received(message: Dictionary)

const HAND_SIZE := 6

## Seconds for a question to arrive and the answer to come back.
var delay := 1.0
## How often an allowed move is refused anyway, from 0 to 1, to see what that looks like.
var refuse_chance := 0.0
## Seconds the other player thinks.
var thinking_time := 0.8

var hands: Array[PackedInt32Array] = [[], []]
var deck: PackedInt32Array = []
var discard: PackedInt32Array = []
var turn := 0
var is_over := false

var _game := 0  # messages from an old game are dropped


## Asks for something. The answer comes later, through [signal received].
func send(request: Dictionary) -> void:
	var game := _game
	await _wait(delay / 2.0)
	if request.type == "start":
		_start()
	elif game == _game:
		_handle(request)


static func fits(card: int, on: int) -> bool:
	return card % 13 == on % 13 or card / 13 == on / 13


func _start() -> void:
	_game += 1
	is_over = false
	var cards := range(52)
	cards.shuffle()
	deck = PackedInt32Array(cards)
	for player in 2:
		hands[player] = deck.slice(-HAND_SIZE)
		deck.resize(deck.size() - HAND_SIZE)
	discard = [_take_from_deck()]
	turn = 0
	_answer(
		{
			"type": "started",
			"hand": hands[0].duplicate(),
			"other_count": HAND_SIZE,
			"deck_count": deck.size(),
			"discard": discard[0],
		}
	)


## Never trusts the player: the same rules are checked again here.
func _handle(request: Dictionary) -> void:
	if is_over or turn != 0:
		_refuse(request, "It is not your turn")
	elif request.type == "draw":
		_draw(0)
	elif request.type == "play":
		if not hands[0].has(request.card):
			_refuse(request, "You do not have that card")
		elif not fits(request.card, discard[-1]):
			_refuse(request, "Another card was played first")
		elif randf() < refuse_chance:
			_refuse(request, "The server said no")
		else:
			_play(0, request.card, request.id)


func _refuse(request: Dictionary, reason: String) -> void:
	_answer({"type": "refused", "id": request.get("id", -1), "reason": reason})


func _play(player: int, card: int, id: int = -1) -> void:
	var index := hands[player].find(card)
	hands[player].remove_at(index)
	discard.append(card)
	_answer({"type": "played", "player": player, "card": card, "index": index, "id": id})
	if hands[player].is_empty():
		_finish(player)
	else:
		_next_turn()


func _draw(player: int) -> void:
	if deck.is_empty():
		_finish(0 if hands[0].size() < hands[1].size() else 1)
		return
	var card := _take_from_deck()
	hands[player].append(card)
	# The other player's card is a secret
	_answer({"type": "drew", "player": player, "card": card if player == 0 else -1})
	_next_turn()


func _take_from_deck() -> int:
	var card := deck[-1]
	deck.resize(deck.size() - 1)
	return card


func _next_turn() -> void:
	turn = 1 - turn
	_answer({"type": "turn", "player": turn})
	if turn == 1:
		_play_for_other()


func _finish(winner: int) -> void:
	is_over = true
	_answer({"type": "over", "winner": winner})


func _play_for_other() -> void:
	var game := _game
	await _wait(thinking_time)
	if game != _game:
		return
	for card in hands[1]:
		if fits(card, discard[-1]):
			_play(1, card)
			return
	_draw(1)


## Messages arrive in the order they were sent, as they do on a reliable connection.
func _answer(message: Dictionary) -> void:
	var game := _game
	await _wait(delay / 2.0)
	if game == _game:
		received.emit(message)


func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds).timeout
