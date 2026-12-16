extends Node3D
## A small creature battle, seen straight from above like Hearthstone.
##
## Spend energy to play cards. Drag a rested creature or a spell onto an enemy to attack. The text
## above the ghost says what it will do when you end your turn.

enum Plan { STRIKE, WAIL, SUMMON }

const CreatureCard := preload("res://addons/card_3d/examples/battle/creature_card.gd")
const Cards := preload("res://addons/card_3d/examples/battle/cards.gd")
const AimArrow := preload("res://addons/card_3d/examples/battle/aim_arrow.gd")
const EnemyRules := preload("res://addons/card_3d/examples/battle/enemy_rules.gd")
const ORANGE := Color(1.0, 0.42, 0.1)
const GREY := Color(0.7, 0.7, 0.72)
const MAX_ENERGY := 8
const MAX_WISPS := 4
const PLAYER_HEALTH := 20

## Seconds between the enemies' actions. 0 does everything at once.
var pause := 0.55
var turn := 0
var energy := 0
var player_health := 0
var ghost: CreatureCard
var plan := Plan.STRIKE
var is_over := false
var is_enemy_turn := false

var _arrow := AimArrow.new()
var _dragged: CreatureCard
var _aiming: CreatureCard  # the card the arrow comes from
var _picked_up_at: Transform3D

@onready var table: CardTable3D = $Table
@onready var hand: CardZone3D = $Table/Hand
@onready var deck: CardZone3D = $Table/Deck
@onready var lane: CardZone3D = $Table/Lane
@onready var enemies: CardZone3D = $Table/Enemies
@onready var lane_light: MeshInstance3D = $Table/Lane/Light
@onready var plan_label: Label3D = $Table/Enemies/Plan
@onready var health_label: Label = %Health
@onready var energy_label: Label = %Energy
@onready var message: Label = %Message
@onready var flash: ColorRect = %Flash


func _ready() -> void:
	table.cards_moved.connect(_on_cards_moved)
	table.cards_targeted.connect(_on_cards_targeted)
	table.drag_started.connect(_on_drag_started)
	table.drag_target_changed.connect(_on_drag_target_changed)
	table.drag_ended.connect(_on_drag_ended)
	add_child(_arrow)
	_arrow.visible = false
	hand.cards_added.connect(_on_hand_cards_added)
	lane.cards_added.connect(_on_lane_cards_added)
	%EndTurn.pressed.connect(end_turn)
	%NewGame.pressed.connect(start)
	start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()


func start() -> void:
	table.cancel_drag()
	for zone: CardZone3D in [hand, deck, lane, enemies]:
		zone.clear()
	turn = 0
	player_health = PLAYER_HEALTH
	is_over = false
	is_enemy_turn = false
	ghost = _add_enemy("ghost")
	_add_enemy("wisp")

	var cards: Array[CardNode3D] = []
	for kind in Cards.ALL:
		for i: int in Cards.ALL[kind].count:
			var card := CreatureCard.new(kind)
			card.face_up = false
			cards.append(card)
	cards.shuffle()
	deck.add_cards(cards)
	_draw_cards(3)
	_begin_turn()


func get_enemies() -> Array[CreatureCard]:
	var result: Array[CreatureCard] = []
	result.assign(enemies.get_cards())
	return result


func end_turn() -> void:
	if is_over or is_enemy_turn:
		return
	table.cancel_drag()
	is_enemy_turn = true
	_update()

	for enemy in get_enemies():
		if enemy.poison > 0:
			_damage(enemy, enemy.poison, CreatureCard.GREEN)
	for enemy in get_enemies():
		if enemy != ghost and not is_over:
			_enemy_hits(enemy)
			if pause > 0.0:
				await get_tree().create_timer(pause).timeout
	if not is_over:
		_carry_out_plan()
		if pause > 0.0:
			await get_tree().create_timer(pause).timeout
	is_enemy_turn = false
	_begin_turn()


func _begin_turn() -> void:
	if is_over:
		_update()
		return
	turn += 1
	energy = mini(turn + 1, MAX_ENERGY)
	ghost.attack = Cards.ALL.ghost.attack + turn / 2
	_choose_plan()
	for card: CreatureCard in lane.get_cards():
		card.is_ready = true
	_draw_cards(1)
	_update()


## Never the same thing twice, and only what is possible.
func _choose_plan() -> void:
	var options: Array[Plan] = [Plan.STRIKE, Plan.WAIL, Plan.SUMMON]
	options.erase(plan)
	if enemies.get_card_count() > MAX_WISPS:
		options.erase(Plan.SUMMON)
	plan = options.pick_random()


func _carry_out_plan() -> void:
	match plan:
		Plan.STRIKE:
			_enemy_hits(ghost)
		Plan.WAIL:
			ghost.shake()
			_damage_player(1)
			for card: CreatureCard in lane.get_cards():
				_damage(card, 1)
		Plan.SUMMON:
			_add_enemy("wisp")


## A guard takes the blow. Without one, the player does.
func _enemy_hits(enemy: CreatureCard) -> void:
	for card: CreatureCard in lane.get_cards():
		if card.kind == "turtle":
			enemy.lunge(card.global_position, pause)
			_damage(card, enemy.attack)
			return
	enemy.lunge(hand.global_position, pause)
	_damage_player(enemy.attack)


func _on_cards_moved(move: CardMove) -> void:
	var card: CreatureCard = move.cards[0]
	_stop_aiming()
	if move.to_zone == lane and move.from_zone == hand:
		energy -= card.cost
		card.is_ready = false
		_on_played(card)
	_update()


## A spell or a creature was dropped on an enemy. The card is on its way back.
func _on_cards_targeted(move: CardMove) -> void:
	var card: CreatureCard = move.cards[0]
	var target: CreatureCard = move.target_card
	_stop_aiming()
	if card.is_spell():
		energy -= card.cost
		_burst(card.global_position, Color(1.0, 0.55, 0.1))
		hand.remove_cards([card])
		card.queue_free()
		_damage(target, card.attack)
	else:
		card.snap_to_target()  # to the player it was never away
		card.lunge(target.global_position, pause * 0.7)
		_fight(card, target)
	_update()


func _on_played(card: CreatureCard) -> void:
	match card.kind:
		"owl":
			_draw_cards(1)
		"devil":
			card.is_ready = true
		"dragon":
			for enemy in get_enemies():
				_burst(enemy.global_position, Color(1.0, 0.55, 0.1))
				_damage(enemy, 2)


func _fight(card: CreatureCard, target: CreatureCard) -> void:
	card.is_ready = false
	if card.kind == "spider":
		target.poison += 1
		target.float_text("Poison", CreatureCard.GREEN)
	_damage(target, card.attack)
	if target != ghost:
		_damage(card, target.attack)


func _damage(card: CreatureCard, amount: int, color: Color = CreatureCard.RED) -> void:
	if is_over:
		return
	card.health -= amount
	card.float_text("-%d" % amount, color)
	card.shake()
	if card.health > 0:
		return
	_burst(card.global_position, Color(0.8, 0.85, 1.0))
	if card == ghost:
		is_over = true
		return
	card.zone.remove_cards([card])
	card.queue_free()


func _damage_player(amount: int) -> void:
	player_health -= amount
	is_over = player_health <= 0
	var tween := flash.create_tween()
	tween.tween_property(flash, "color:a", 0.35, 0.05)
	tween.tween_property(flash, "color:a", 0.0, 0.35)
	_update()


## Wisps join on the side with fewer, so that the ghost stays in the middle.
func _add_enemy(kind: String) -> CreatureCard:
	var enemy := CreatureCard.new(kind)
	enemy.hover_lift = Vector3.ZERO
	enemy.hover_scale = 1.0
	var left := enemies.get_card_index(ghost) if is_instance_valid(ghost) else 0
	var right := enemies.get_card_count() - left - 1
	enemies.add_card(enemy, 0 if left < right else -1)
	enemy.snap_to_target()
	if kind == "wisp":
		_burst(enemy.global_position, Color(0.6, 0.8, 1.0))
	return enemy


func _draw_cards(count: int) -> void:
	var cards := deck.get_cards().slice(-count)
	cards.reverse()
	for card in cards:
		card.face_up = true
	hand.add_cards(cards, -1, 0.12)


## Cards in the hand grow a lot under the mouse, so that they can be read.
func _on_hand_cards_added(move: CardMove) -> void:
	for card in move.cards:
		card.hover_lift = Vector3(0.0, 1.5, 0.5)
		card.hover_scale = 1.5


func _on_lane_cards_added(move: CardMove) -> void:
	for card: CreatureCard in move.cards:
		card.is_on_board = true
		card.hover_lift = Vector3(0.0, 0.0, 0.2)
		card.hover_scale = 1.08


## Shows where the card may go.
func _on_drag_started(cards: Array[CardNode3D]) -> void:
	var card: CreatureCard = cards[0]
	_dragged = card
	_picked_up_at = card.global_transform
	if card.is_spell() or card.is_on_board:
		for enemy in get_enemies():
			if EnemyRules.can_hit(card, enemy):
				enemy.edge = CreatureCard.Edge.TARGET
	else:
		lane_light.visible = true
	if card.is_on_board:
		_start_aiming(card)


## Shows what would be hit. A spell is a card in the hand, and an arrow as soon as it leaves it.
func _on_drag_target_changed(zone: CardZone3D, is_allowed: bool, target: CardNode3D) -> void:
	for enemy in get_enemies():
		if enemy.edge != CreatureCard.Edge.NONE:
			var is_aimed := is_allowed and enemy == target
			enemy.edge = CreatureCard.Edge.AIMED if is_aimed else CreatureCard.Edge.TARGET

	if not table.is_dragging():
		return
	var card := _dragged
	if card.is_spell():
		if zone == hand:
			_stop_aiming()
		elif not _aiming:
			_start_aiming(card)
	_arrow.is_blocked = zone == enemies and target != null and not is_allowed
	_arrow.color = GREY if _arrow.is_blocked else ORANGE
	if _arrow.is_blocked:
		var enemy: CreatureCard = target
		enemy.shake()
		enemy.float_text("Immune", CreatureCard.BLUE)


func _on_drag_ended(_cards: Array[CardNode3D]) -> void:
	if is_queued_for_deletion():
		return  # leaving the game ends the drag too
	if _aiming:
		_aiming.snap_to_target()  # to the player it was never away
	_stop_aiming()
	_update()


func _start_aiming(card: CreatureCard) -> void:
	_aiming = card
	_arrow.from = _picked_up_at.origin
	_arrow.color = ORANGE
	_arrow.is_blocked = false
	_arrow.visible = true
	card.start_aiming(_picked_up_at)


func _stop_aiming() -> void:
	_arrow.visible = false
	if is_instance_valid(_aiming):
		_aiming.stop_aiming()
	_aiming = null


func _update() -> void:
	lane_light.visible = false
	for enemy in get_enemies():
		enemy.edge = CreatureCard.Edge.NONE
	var can_act := not is_over and not is_enemy_turn
	var has_room := lane.get_card_count() < lane.rules.capacity
	for card: CreatureCard in hand.get_cards():
		card.is_ready = can_act and card.cost <= energy and (card.is_spell() or has_room)
	if not can_act:
		for card: CreatureCard in lane.get_cards():
			card.is_ready = false

	health_label.text = "Health %d" % maxi(player_health, 0)
	energy_label.text = "Energy %d / %d" % [energy, mini(turn + 1, MAX_ENERGY)]
	%EndTurn.disabled = not can_act
	%NewGame.disabled = is_enemy_turn  # the enemies' actions would carry on into the new game
	message.visible = is_over
	message.text = "The ghost won" if player_health <= 0 else "You won!"
	plan_label.visible = not is_over
	match plan:
		Plan.STRIKE:
			plan_label.text = "Next: hits you for %d" % ghost.attack
		Plan.WAIL:
			plan_label.text = "Next: 1 damage to you and all your creatures"
		Plan.SUMMON:
			plan_label.text = "Next: calls another wisp"


## Sparks, for hits and things that disappear.
func _burst(at: Vector3, color: Color) -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.16, 0.16)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = color
	mesh.material = paint
	var sparks := CPUParticles3D.new()
	sparks.mesh = mesh
	sparks.amount = 28
	sparks.lifetime = 0.7
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.BACK
	sparks.spread = 80.0
	sparks.gravity = Vector3(0.0, -6.0, 0.0)
	sparks.initial_velocity_min = 3.0
	sparks.initial_velocity_max = 7.0
	sparks.position = to_local(at) + Vector3(0.0, 0.0, 0.5)  # before it is added, or it starts at 0
	add_child(sparks)
	sparks.finished.connect(sparks.queue_free)
