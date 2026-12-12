extends Node3D
## A small creature battle, seen straight from above like Hearthstone.
##
## Each turn you may play one creature from your hand. From the next turn on, drag it onto the enemy
## to attack. Then the enemy hits your first creature, or you if there is none.

const CreatureCard := preload("res://games/battle/creature_card.gd")
## Attack and health.
const CREATURES: Dictionary[String, Vector2i] = {
	"owl": Vector2i(1, 5),
	"spider": Vector2i(2, 4),
	"devil": Vector2i(4, 2),
	"dragon": Vector2i(3, 4),
}

## The ghost gets stronger every other turn, so do not wait too long.
const GHOST := Vector2i(3, 33)

var turn := 0
var player_health := 0
var enemy: CreatureCard
var is_over := false

@onready var table: CardTable3D = $Table
@onready var hand: CardZone3D = $Table/Hand
@onready var deck: CardZone3D = $Table/Deck
@onready var board: CardZone3D = $Table/Board
@onready var enemy_zone: CardZone3D = $Table/Enemy
@onready var status: Label = %Status


func _ready() -> void:
	table.cards_moved.connect(_on_cards_moved)
	hand.cards_added.connect(_on_hand_cards_added)
	board.cards_added.connect(_on_board_cards_added)
	%EndTurn.pressed.connect(end_turn)
	%NewGame.pressed.connect(start)
	start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()


func start() -> void:
	table.cancel_drag()
	for zone: CardZone3D in [hand, deck, board, enemy_zone]:
		zone.clear()
	turn = 1
	player_health = 10
	is_over = false

	enemy = CreatureCard.new("ghost", GHOST.x, GHOST.y)
	enemy.hover_lift = Vector3.ZERO
	enemy.hover_scale = 1.0
	enemy_zone.add_card(enemy)

	var cards: Array[CardNode3D] = []
	for creature in CREATURES:
		for i in 3:
			var card := CreatureCard.new(creature, CREATURES[creature].x, CREATURES[creature].y)
			card.face_up = false
			cards.append(card)
	cards.shuffle()
	deck.add_cards(cards)
	_draw_cards(3)
	_begin_turn()


func end_turn() -> void:
	if is_over:
		return
	table.cancel_drag()
	_enemy_attacks()
	turn += 1
	enemy.attack = GHOST.x + turn / 2
	_begin_turn()


func _begin_turn() -> void:
	if player_health <= 0:
		is_over = true
	board.rules.allow_drop = not is_over
	_draw_cards(1)
	for card: CreatureCard in board.cards:
		card.can_attack = not is_over
	_update_status()


func _draw_cards(count: int) -> void:
	var cards := deck.cards.slice(-count)
	cards.reverse()
	for card in cards:
		card.face_up = true
	hand.add_cards(cards, -1, 0.12)


func _on_cards_moved(move: CardMove) -> void:
	if move.to_zone == enemy_zone:
		board.add_cards(move.cards, move.from_indices[0])  # it flies back by itself
		_attack(move.cards[0])
	elif move.to_zone == board:
		board.rules.allow_drop = false  # one a turn
	_update_status()


func _attack(creature: CreatureCard) -> void:
	creature.can_attack = false
	enemy.health -= creature.attack
	enemy.show_damage(creature.attack)
	if enemy.health <= 0:
		is_over = true
		board.rules.allow_drop = false
		for card: CreatureCard in board.cards:
			card.can_attack = false


func _enemy_attacks() -> void:
	if board.cards.is_empty():
		player_health -= enemy.attack
		return
	var creature: CreatureCard = board.cards[0]
	creature.health -= enemy.attack
	creature.show_damage(enemy.attack)
	if creature.health <= 0:
		board.remove_cards([creature])
		creature.queue_free()


## Cards in the hand grow a lot under the mouse, so that they can be read.
func _on_hand_cards_added(move: CardMove) -> void:
	for card in move.cards:
		card.hover_lift = Vector3(0.0, 1.5, 0.5)
		card.hover_scale = 1.4


func _on_board_cards_added(move: CardMove) -> void:
	for card in move.cards:
		card.hover_lift = Vector3(0.0, 0.0, 0.2)
		card.hover_scale = 1.08


func _update_status() -> void:
	%EndTurn.disabled = is_over
	if is_over:
		status.text = "You won!" if enemy.health <= 0 else "The ghost won"
		return
	var ready_count := board.cards.filter(func(card): return card.can_attack).size()
	var lines: PackedStringArray = ["Turn %d" % turn, "Your health: %d" % player_health]
	if board.rules.allow_drop and not hand.cards.is_empty():
		lines.append("Play a creature")
	if ready_count > 0:
		lines.append("%d ready to attack" % ready_count)
	status.text = "\n".join(lines)
