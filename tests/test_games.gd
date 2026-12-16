extends "res://tests/test_case.gd"
## Plays the example games through the library, the way a player would.

const Solitaire := preload("res://addons/card_3d/examples/solitaire/solitaire.gd")
const Battle := preload("res://addons/card_3d/examples/battle/battle.gd")
const Online := preload("res://addons/card_3d/examples/online/online.gd")
const Playground := preload("res://addons/card_3d/examples/playground/playground.gd")
const PlayingCard := preload("res://addons/card_3d/examples/playing_card.gd")
const Cards := preload("res://addons/card_3d/examples/battle/cards.gd")
const CreatureCard := preload("res://addons/card_3d/examples/battle/creature_card.gd")


func test_card_table_draws_plays_and_takes_back() -> void:
	var game := _open_playground()
	game.camera.make_current()
	camera = game.camera
	game.gather()
	await settle()
	for i in 3:
		click(on_screen(game.deck.global_position))
	await settle()
	check(game.hands[0].get_card_count(), 3, "a click on the deck draws")
	var card := game.hands[0].get_card(0)
	check(card.face_up, true, "face up")
	click(over(card))
	check(card.zone, game.row, "a click plays a card")
	await settle()
	click(over(card))
	check(card.zone, game.hands[0], "another click takes it back")
	await settle()
	await drag_and_drop(over(card), on_screen(game.discard.global_position))
	check(card.zone, game.hands[0], "the discard pile is not there yet")
	game.panel.set_value("table.discard", true)
	await settle()
	await drag_and_drop(over(card), on_screen(game.discard.global_position))
	check(card.zone, game.discard, "now it is")


func test_solitaire_deals_the_right_columns() -> void:
	var game := _open_solitaire(1)
	for i in 7:
		check(game.columns[i].get_card_count(), i + 1, "cards in column %d" % (i + 1))
		for card in game.columns[i].get_cards():
			check(card.face_up, card == game.columns[i].get_card(-1), "only the last is face up")
	check(game.stock.get_card_count(), 24, "stock")


func test_solitaire_column_rules() -> void:
	var game := _open_solitaire(1)
	_arrange(game.columns[0], [_card(3, 13), _card(2, 12), _card(3, 11)])
	_arrange(game.columns[1], [_card(0, 13)])
	_arrange(game.columns[2], [_card(1, 13)])
	_arrange(game.columns[3], [])

	check(_drag(game, game.columns[0], 1, game.columns[2]), false, "red queen on red king")
	check(_drag(game, game.columns[0], 1, game.columns[3]), false, "queen on an empty column")
	check(_drag(game, game.columns[0], 1, game.columns[1]), true, "red queen on black king")
	check(game.columns[1].get_card_count(), 3, "the jack came along")
	check(_drag(game, game.columns[1], 0, game.columns[3]), true, "king on an empty column")


## Found by the user: a card dropped high up on a column went in under the face-down cards.
func test_solitaire_drops_go_on_the_end_of_a_column() -> void:
	var game := _open_solitaire(1)
	camera.free()
	camera = game.camera
	_arrange(game.columns[0], [_card(1, 12)])
	_arrange(game.columns[6], [_card(0, 2), _card(0, 3), _card(0, 4), _card(3, 13)])
	for i in 3:
		game.columns[6].get_card(i).face_up = false
	await frames(2)

	var queen := game.columns[0].get_card(0)
	var top_of_column := over(game.columns[6].get_card(0), Vector3(0, 1.6, 0))
	await drag_and_drop(over(queen), top_of_column)
	check(game.columns[6].get_card(-1) == queen, true, "the queen is last")


func test_solitaire_foundation_rules() -> void:
	var game := _open_solitaire(1)
	_arrange(game.columns[0], [_card(1, 2), _card(0, 1)])
	_arrange(game.columns[1], [_card(0, 3), _card(0, 2)])
	var up := game.foundations[0]
	check(_drag(game, game.columns[1], 1, up), false, "two on an empty foundation")
	check(_drag(game, game.columns[0], 1, up), true, "ace")
	check(_drag(game, game.columns[0], 0, up), false, "two of another suit")
	check(_drag(game, game.columns[1], 0, up), false, "two cards at once")
	check(_drag(game, game.columns[1], 1, up), true, "two of the same suit")


func test_solitaire_turns_over_the_card_underneath_and_undoes_it() -> void:
	var game := _open_solitaire(1)
	_arrange(game.columns[0], [_card(2, 5), _card(0, 1)])
	var below := game.columns[0].get_card(0)
	below.face_up = false
	game._send_to_foundation(game.columns[0].get_card(1))
	check(game.foundations[0].get_card_count(), 1, "the ace went up")
	check(below.face_up, true, "turned over")
	game.undo()
	check(below.face_up, false, "turned back")
	check(game.columns[0].get_card_count(), 2, "the ace is back")


## Random legal moves must never lose a card, and undoing them all must give back the deal.
func test_solitaire_survives_random_play_and_undo() -> void:
	var moved := 0
	for game_seed in 5:
		var game := _open_solitaire(game_seed)
		var start := _describe(game)
		var zones: Array[CardZone3D] = [game.waste]
		zones.append_array(game.columns)
		for turn in 600:
			var from: CardZone3D = zones.pick_random()
			if from.get_card_count() == 0 or turn % 10 == 0:
				game.draw_card()
			else:
				var index := randi() % from.get_card_count()
				for to: CardZone3D in game.columns + game.foundations:
					if _drag(game, from, index, to):
						moved += 1
						break
		check(_count_cards(game), 52, "cards in play")
		for column in game.columns:
			var is_run := false
			for card in column.get_cards():
				if is_run and not card.face_up:
					failures.append("%s has a face-down card on a face-up one" % column.name)
				is_run = card.face_up
		while not game._history.is_empty():
			game.undo()
		check(_describe(game), start, "the deal after undoing everything, seed %d" % game_seed)
		game.free()
	print("    (%d random solitaire moves)" % moved)
	if moved < 20:
		failures.append("only %d moves were legal, so this tested little" % moved)


func test_solitaire_win_animation_leaves_the_game_alone() -> void:
	var game := _open_solitaire(1)
	game.win()
	check(game.is_won(), true, "won")
	for foundation in game.foundations:
		check(foundation.get_cards().map(func(card): return card.rank), range(1, 14), "ace to king")
	var animation := game.win_animation
	animation.play(game.foundations)
	for i in 60:
		animation._advance()
	check(
		game.foundations.any(func(zone): return not zone.get_card(-1).visible), true, "taking off"
	)
	animation.stop()
	check(game.foundations.all(func(zone): return zone.get_card(-1).visible), true, "all back")

	animation.play(game.foundations)
	var steps := 0
	while animation.is_playing and steps < 10000:
		steps += 1
		animation._advance()
	check(animation.is_playing, false, "the animation ends")
	check(animation._hidden.size(), 52, "every card flew")
	game.deal()
	check(game.is_won(), false, "a new game")
	check(
		animation.get_children().all(func(trail): return trail.is_queued_for_deletion()),
		true,
		"clean"
	)


## Every setting at its lowest, highest and first value, while cards are about.
func test_playground_settings_never_lose_a_card() -> void:
	var game := _open_playground()
	game.panel.set_value("deal.gap", 0.0)
	game.deal()
	for key in game.panel.get_keys():
		var first: Variant = game.panel.get_value(key)
		var others: Array = []
		if first is bool:
			others = [not first]
		elif key.ends_with(".shape"):
			others = [0, 1, 2, 3]
		elif key.ends_with(".drop_mode"):
			others = [0, 1, 2]
		elif key != "time.speed":
			others = [-1000.0, 1000.0] if key != "players.seat" else [0]
		for value: Variant in others + [first]:
			game.panel.set_value(key, value)
			game.deal()
			await frames(1)
			_check_playground(game, key)
		check(game.panel.get_value(key), first, key + " is back")
	game.panel.set_value("deal.gap", 0.0)
	for players in [4, 2, 6, 1]:
		game.panel.set_value("players.count", players)
		game.panel.set_value("players.seat", players - 1)
		game.deal()
		check(game.hands.size(), players, "hands")
		check(game.seat, players - 1, "seat")
		_check_playground(game, "%d players" % players)
	game.panel.reset()
	check(game.panel.describe_changes(), "", "nothing differs after a reset")
	game.gather()
	check(game.deck.get_card_count(), 52, "everything is in the deck")


func test_playground_aims_at_a_card_on_the_row() -> void:
	var game := _open_playground()
	game.camera.make_current()
	camera = game.camera
	game.panel.set_value("camera.glide_time", 0.0)
	game.panel.set_value("deal.gap", 0.0)
	game.panel.set_value("row.rules.drop_mode", CardZoneRules.DropMode.TARGET)
	game.deal()
	game.row.add_card(game.deck.get_card(-1))
	await settle()
	var target := game.row.get_card(0)
	var face_up := target.face_up
	var card := game.hands[0].get_card(2)
	await drag(over(card), over(target))
	check(game._aim_mark.visible, true, "the aimed card is marked")
	release(over(target))
	check(card.zone, game.hands[0], "the card went back")
	check(game.row.get_card_count(), 1, "nothing joined the row")
	check(target.face_up, not face_up, "the aimed card turned over")
	check(game._aim_mark.visible, false, "no mark after the drop")
	game.free()


func test_playground_drags_from_any_seat() -> void:
	var game := _open_playground()
	game.camera.make_current()
	camera = game.camera
	game.panel.set_value("camera.glide_time", 0.0)
	game.panel.set_value("deal.gap", 0.0)
	game.panel.set_value("players.count", 4)
	game.gather()
	game.deal()
	for seat in 4:
		game.panel.set_value("players.seat", seat)
		await settle()
		var card := game.hands[seat].get_card(3)
		await drag_and_drop(over(card), on_screen(game.row.global_position))
		check(card.zone, game.row, "dragged from seat %d" % seat)


func _open_playground() -> Playground:
	var game: Playground = (
		load("res://addons/card_3d/examples/playground/playground.tscn").instantiate()
	)
	add_child(game)
	return game


func _check_playground(game: Playground, when: String) -> void:
	var count := 0
	for zone in game._get_zones():
		count += zone.get_card_count()
		for slot in zone._slots:
			check(slot.is_finite(), true, when + ": places")
	check(count, 52, when + ": cards")


func test_battle_cards_cost_energy() -> void:
	var game := _open_battle(1)
	_arrange(game.hand, [_creature("owl"), _creature("owl"), _creature("dragon")])
	game._update()
	check(game.energy, 2, "energy on the first turn")
	check(_drag(game, game.hand, 2, game.lane), false, "a dragon is too expensive")
	var cards_before := game.hand.get_card_count()
	check(_drag(game, game.hand, 0, game.lane), true, "play an owl")
	check(game.energy, 1, "energy left")
	check(game.hand.get_card_count(), cards_before, "the owl drew a card")
	check(_drag(game, game.hand, 0, game.ghost), false, "attack from the hand")


func test_battle_creatures_rest_then_attack_and_come_back() -> void:
	var game := _open_battle(1)
	var spider := _creature("spider")
	_arrange(game.hand, [spider])
	game._update()
	check(_drag(game, game.hand, 0, game.lane), true, "play a spider")
	check(_drag(game, game.lane, 0, game.ghost), false, "attack at once")
	game.end_turn()
	spider.health = 3

	var health := game.ghost.health
	check(_drag(game, game.lane, 0, game.ghost), true, "attack")
	check(game.ghost.health, health - 2, "ghost health")
	check(game.lane.get_card(0) == spider, true, "back on the board")
	check(_drag(game, game.lane, 0, game.ghost), false, "attack twice")
	game.end_turn()
	check(game.ghost.health, health - 3, "poison")


func test_battle_shows_the_enemy_that_would_be_hit() -> void:
	var game := _open_battle(1)
	var wisp: CreatureCard = game.enemies.get_card(1)
	game.energy = 20
	var owl := _creature("owl")
	_arrange(game.hand, [_creature("fireball"), _creature("dragon")])
	game.lane.add_card(owl)
	owl.is_ready = true
	game._update()

	game.table.pick_up(game.hand.get_card(0))
	check(game.ghost.edge, CreatureCard.Edge.TARGET, "may be hit")
	check(wisp.edge, CreatureCard.Edge.NONE, "a spell cannot hit a wisp")
	game.table._set_target(game.hand, 0)
	check(game._arrow.visible, false, "still a card")
	game.table._set_target(game.enemies, -1, game.ghost)
	check(game._arrow.visible, true, "an arrow outside the hand")
	check(game.ghost.edge, CreatureCard.Edge.AIMED, "over the ghost")
	game.table._set_target(game.enemies, -1, wisp)
	check(game.ghost.edge, CreatureCard.Edge.TARGET, "left the ghost")
	check(game._arrow.is_blocked, true, "the wisp refuses")
	game.table._set_target(game.hand, 0)
	check(game._arrow.visible, false, "a card again")
	game.table._set_target(game.enemies, -1, wisp)
	check(game.table.drop_on_card(wisp), false, "refused")
	check(game.hand.get_card_count(), 2, "the spell is back")
	check(game._arrow.visible, false, "no arrow left")
	check(game.ghost.edge, CreatureCard.Edge.NONE, "no edges left")

	game.table.pick_up(owl)
	check(game._arrow.visible, true, "creatures aim at once")
	check(wisp.edge, CreatureCard.Edge.TARGET, "a creature can hit a wisp")
	check(game.table.drop_on_card(wisp), true, "attack")
	check(game._arrow.visible, false, "no arrow after the attack")
	check(wisp.health, 2, "hit")
	game.energy = 20

	game._update()
	game.table.pick_up(game.hand.get_card(1))
	game.table._set_target(game.enemies, -1, game.ghost)
	check(game.ghost.edge, CreatureCard.Edge.NONE, "a creature from the hand cannot hit")
	game.table.cancel_drag()


func test_battle_wisps_join_both_sides_of_the_ghost() -> void:
	var game := _open_battle(1)
	for i in 3:
		game._add_enemy("wisp")
	check(game.enemies.get_card_index(game.ghost), 2, "the ghost is in the middle")
	for i in 20:
		game._choose_plan()
		check(game.plan != Battle.Plan.SUMMON, true, "no room for another wisp")


## CI fails on script errors, which is what this used to cause.
func test_battle_can_be_left_while_aiming() -> void:
	var game := _open_battle(1)
	_arrange(game.hand, [_creature("fireball")])
	game._update()
	game.table.pick_up(game.hand.get_card(0))
	game.table._set_target(game.enemies, -1, game.ghost)
	game.queue_free()
	await frames(2)
	check(is_instance_valid(game), false, "gone")


func test_battle_effects() -> void:
	var game := _open_battle(1)
	var wisp: CreatureCard = game.enemies.get_card(1)
	wisp.health = 2
	game.energy = 20
	_arrange(game.hand, [_creature("devil"), _creature("fireball"), _creature("dragon")])
	game._update()

	check(_drag(game, game.hand, 0, game.lane), true, "play a devil")
	check(_drag(game, game.hand, 0, game.lane), false, "a spell on the board")
	check(_drag(game, game.hand, 0, game.ghost), true, "fireball")
	check(game.ghost.health, Cards.ALL.ghost.health - 4, "fireball damage")
	check(
		game.hand.get_cards().any(func(c): return c.kind == "fireball"), false, "the spell is gone"
	)
	check(_drag(game, game.hand, 0, game.lane), true, "play a dragon")
	check(game.ghost.health, Cards.ALL.ghost.health - 6, "dragon damage")
	check(wisp.is_queued_for_deletion(), true, "the dragon killed the wisp")
	var devil := game.lane.get_cards().filter(func(card): return card.kind == "devil")
	check(devil.size(), 1, "the devil survived")
	var at := game.lane.get_card_index(devil[0])
	check(_drag(game, game.lane, at, game.ghost), true, "a devil attacks at once")


func test_battle_turtle_takes_the_hits() -> void:
	var game := _open_battle(1)
	game.plan = Battle.Plan.STRIKE
	game.end_turn()
	check(game.player_health < Battle.PLAYER_HEALTH, true, "hit without a turtle")

	var turtle := _creature("turtle")
	game.lane.add_card(turtle)
	game.plan = Battle.Plan.STRIKE
	var health := game.player_health
	game.end_turn()
	check(game.player_health, health, "player health")
	check(turtle.health < 6, true, "the turtle was hit")


## It is a demo, so it should be quick to win. Doing nothing must still lose.
func test_battle_is_easy_to_win_but_can_be_lost() -> void:
	var random_wins := _count_wins(false)
	var planned_wins := _count_wins(true)
	print("    (battles won of 40: random %d, with a plan %d)" % [random_wins, planned_wins])
	if planned_wins < 36:
		failures.append("a simple plan won only %d of 40" % planned_wins)

	var idle := _open_battle(1)
	while not idle.is_over and idle.turn < 60:
		idle.end_turn()
	check(idle.player_health <= 0, true, "doing nothing loses")


## Whole games against the pretend server. The table must always agree with it.
func test_online_games_stay_in_step_with_the_server() -> void:
	var refused := {"count": 0}
	for game_seed in 20:
		var game := _open_online(game_seed)
		game.server.refuse_chance = 0.3
		game.server.received.connect(func(message): refused.count += int(message.type == "refused"))
		var moves := 0
		while not game.is_over and moves < 300:
			moves += 1
			var fitting := game.hand.get_cards().filter(
				func(card): return Online.PretendServer.fits(card.id, game.discard.get_card(-1).id)
			)
			if fitting.is_empty():
				game.draw_card()
			else:
				check(game.table.pick_up(fitting[0]), true, "pick up")
				game.table.drop_on(game.discard)
			_check_online(game)
		check(game.is_over, true, "the game ends")
		game.free()
	if refused.count < 20:
		failures.append("only %d moves were refused, so this tested little" % refused.count)


func test_online_moves_land_at_once_and_go_back_if_refused() -> void:
	var game := _open_online(3)
	game.server.delay = 0.2
	game.server.thinking_time = 5.0
	for refuse: bool in [true, false]:
		game.server.refuse_chance = 1.0 if refuse else 0.0
		var fitting := game.hand.get_cards().filter(
			func(card): return Online.PretendServer.fits(card.id, game.discard.get_card(-1).id)
		)
		var size_before := game.hand.get_card_count()
		game.table.pick_up(fitting[0])
		game.table.drop_on(game.discard)
		check(game.hand.get_card_count(), size_before - 1, "hand before the answer")
		check(game.discard.get_card(-1), fitting[0], "on the pile before the answer")
		check(fitting[0].is_asking, true, "shown as asking")
		await get_tree().create_timer(0.35).timeout
		check(game.hand.get_card_count(), size_before - int(not refuse), "hand after the answer")
		check(fitting[0].is_asking, false, "no longer asking")
		_check_online(game)
	game.free()


func _check_online(game: Online) -> void:
	var mine := game.hand.get_cards().map(func(card): return card.id)
	mine.sort()
	var expected := Array(game.server.hands[0])
	expected.sort()
	check(mine, expected, "my hand")
	check(game.other_hand.get_card_count(), game.server.hands[1].size(), "the other hand")
	check(game.deck.get_card_count(), game.server.deck.size(), "deck")
	check(
		game.discard.get_cards().map(func(card): return card.id),
		Array(game.server.discard),
		"discard"
	)
	for card in game.other_hand.get_cards() + game.deck.get_cards():
		check(card.id, -1, "cards I may not know")


func _open_online(game_seed: int) -> Online:
	seed(game_seed)
	var game: Online = load("res://addons/card_3d/examples/online/online.tscn").instantiate()
	game.get_node("%Delay").value = 0.0
	game.get_node("PretendServer").thinking_time = 0.0
	add_child(game)
	return game


func _count_wins(has_plan: bool) -> int:
	var wins := 0
	for game_seed in 40:
		var game := _open_battle(game_seed)
		while not game.is_over and game.turn < 60:
			while _play_one(game, has_plan):
				pass
			game.end_turn()
		check(game.is_over, true, "the battle ends")
		wins += int(game.ghost.health <= 0)
		game.free()
	return wins


## Makes one move. Returns false when there is nothing left to do this turn.
func _play_one(game: Battle, has_plan: bool) -> bool:
	if game.is_over:
		return false
	var options: Array = []
	for card: CreatureCard in game.hand.get_cards() + game.lane.get_cards():
		if not card.is_ready:
			continue
		if not card.is_on_board and not card.is_spell():
			options.append([card, game.lane, card.cost])
			continue
		for enemy: CreatureCard in game.enemies.get_cards():
			if not Battle.EnemyRules.can_hit(card, enemy):
				continue
			# Kill wisps where it costs little, and otherwise hit the ghost
			var is_wisp := enemy != game.ghost
			var is_good := is_wisp and card.attack >= enemy.health and card.kind != "spider"
			options.append([card, enemy, 20 if is_good else (0 if is_wisp else 10)])
	if options.is_empty():
		return false
	var choice: Array = options.pick_random()
	if has_plan:
		for option: Array in options:
			if option[2] > choice[2]:
				choice = option
	return _drag(game, choice[0].zone, choice[0].zone.get_card_index(choice[0]), choice[1])


func _open_solitaire(game_seed: int) -> Solitaire:
	seed(game_seed)
	var game: Solitaire = (
		load("res://addons/card_3d/examples/solitaire/solitaire.tscn").instantiate()
	)
	add_child(game)
	return game


func _open_battle(game_seed: int) -> Battle:
	seed(game_seed)
	var game: Battle = load("res://addons/card_3d/examples/battle/battle.tscn").instantiate()
	game.pause = 0.0
	add_child(game)
	return game


## Picks up a card and drops it somewhere in a zone, or on a card, following the rules. Returns
## true if the move was allowed.
func _drag(game: Node, from: CardZone3D, index: int, to: Object) -> bool:
	var game_table: CardTable3D = game.table
	if not game_table.pick_up(from.get_card(index)):
		return false
	if to is CardNode3D:
		return game_table.drop_on_card(to)
	var zone: CardZone3D = to
	# The picked card comes with the ones on top of it, and they do not count where they came from
	var held := from.get_card_count() - index
	var room := zone.get_card_count() - (held if zone == from else 0)
	return game_table.drop_on(zone, randi() % (room + 1))


func _creature(kind: String) -> CreatureCard:
	return CreatureCard.new(kind)


func _card(suit: int, rank: int) -> PlayingCard:
	return PlayingCard.new(suit, rank)


func _arrange(zone: CardZone3D, cards: Array[CardNode3D]) -> void:
	zone.clear()
	zone.add_cards(cards)


func _all_zones(game: Solitaire) -> Array[CardZone3D]:
	var zones: Array[CardZone3D] = [game.stock, game.waste]
	zones.append_array(game.foundations)
	zones.append_array(game.columns)
	return zones


func _count_cards(game: Solitaire) -> int:
	return _all_zones(game).reduce(func(sum, zone): return sum + zone.get_card_count(), 0)


func _describe(game: Solitaire) -> String:
	var result := ""
	for zone in _all_zones(game):
		result += "\n%s:" % zone.name
		for card: PlayingCard in zone.get_cards():
			result += " %d-%d%s" % [card.suit, card.rank, "" if card.face_up else "x"]
	return result
