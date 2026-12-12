extends "res://tests/test_case.gd"
## Plays the example games through the library, the way a player would.

const Solitaire := preload("res://games/solitaire/solitaire.gd")
const Battle := preload("res://games/battle/battle.gd")
const PlayingCard := preload("res://demo/playing_card.gd")
const Cards := preload("res://games/battle/cards.gd")
const CreatureCard := preload("res://games/battle/creature_card.gd")


func test_solitaire_deals_the_right_columns() -> void:
	var game := _open_solitaire(1)
	for i in 7:
		check(game.columns[i].cards.size(), i + 1, "cards in column %d" % (i + 1))
		for card in game.columns[i].cards:
			check(card.face_up, card == game.columns[i].cards.back(), "only the last is face up")
	check(game.stock.cards.size(), 24, "stock")


func test_solitaire_column_rules() -> void:
	var game := _open_solitaire(1)
	_arrange(game.columns[0], [_card(3, 13), _card(2, 12), _card(3, 11)])
	_arrange(game.columns[1], [_card(0, 13)])
	_arrange(game.columns[2], [_card(1, 13)])
	_arrange(game.columns[3], [])

	check(_drag(game, game.columns[0], 1, game.columns[2]), false, "red queen on red king")
	check(_drag(game, game.columns[0], 1, game.columns[3]), false, "queen on an empty column")
	check(_drag(game, game.columns[0], 1, game.columns[1]), true, "red queen on black king")
	check(game.columns[1].cards.size(), 3, "the jack came along")
	check(_drag(game, game.columns[1], 0, game.columns[3]), true, "king on an empty column")


## Found by the user: a card dropped high up on a column went in under the face-down cards.
func test_solitaire_drops_go_on_the_end_of_a_column() -> void:
	var game := _open_solitaire(1)
	camera.free()
	camera = game.camera
	_arrange(game.columns[0], [_card(1, 12)])
	_arrange(game.columns[6], [_card(0, 2), _card(0, 3), _card(0, 4), _card(3, 13)])
	for i in 3:
		game.columns[6].cards[i].face_up = false
	await frames(2)

	var queen := game.columns[0].cards[0]
	var top_of_column := over(game.columns[6].cards[0], Vector3(0, 1.6, 0))
	await drag_and_drop(over(queen), top_of_column)
	check(game.columns[6].cards.back() == queen, true, "the queen is last")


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
	var below := game.columns[0].cards[0]
	below.face_up = false
	game._send_to_foundation(game.columns[0].cards[1])
	check(game.foundations[0].cards.size(), 1, "the ace went up")
	check(below.face_up, true, "turned over")
	game.undo()
	check(below.face_up, false, "turned back")
	check(game.columns[0].cards.size(), 2, "the ace is back")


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
			if from.cards.is_empty() or turn % 10 == 0:
				game.draw_card()
			else:
				var index := randi() % from.cards.size()
				for to: CardZone3D in game.columns + game.foundations:
					if _drag(game, from, index, to):
						moved += 1
						break
		check(_count_cards(game), 52, "cards in play")
		for column in game.columns:
			var is_run := false
			for card in column.cards:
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


func test_battle_cards_cost_energy() -> void:
	var game := _open_battle(1)
	_arrange(game.hand, [_creature("owl"), _creature("owl"), _creature("dragon")])
	game._update()
	check(game.energy, 2, "energy on the first turn")
	check(_drag(game, game.hand, 2, game.lane), false, "a dragon is too expensive")
	var cards_before := game.hand.cards.size()
	check(_drag(game, game.hand, 0, game.lane), true, "play an owl")
	check(game.energy, 1, "energy left")
	check(game.hand.cards.size(), cards_before, "the owl drew a card")
	check(_drag(game, game.hand, 0, game.ghost_zone), false, "attack from the hand")


func test_battle_creatures_rest_then_attack_and_come_back() -> void:
	var game := _open_battle(1)
	var spider := _creature("spider")
	_arrange(game.hand, [spider])
	game._update()
	check(_drag(game, game.hand, 0, game.lane), true, "play a spider")
	check(_drag(game, game.lane, 0, game.ghost_zone), false, "attack at once")
	game.end_turn()
	spider.health = 3

	var health := game.ghost.health
	check(_drag(game, game.lane, 0, game.ghost_zone), true, "attack")
	check(game.ghost.health, health - 2, "ghost health")
	check(game.lane.cards[0] == spider, true, "back on the board")
	check(_drag(game, game.lane, 0, game.ghost_zone), false, "attack twice")
	game.end_turn()
	check(game.ghost.health, health - 3, "poison")


func test_battle_effects() -> void:
	var game := _open_battle(1)
	var wisp: CreatureCard = game.spots[1].cards[0]
	wisp.health = 2
	game.energy = 20
	_arrange(game.hand, [_creature("devil"), _creature("fireball"), _creature("dragon")])
	game._update()

	check(_drag(game, game.hand, 0, game.lane), true, "play a devil")
	check(_drag(game, game.hand, 0, game.lane), false, "a spell on the board")
	check(_drag(game, game.hand, 0, game.ghost_zone), true, "fireball")
	check(game.ghost.health, Cards.ALL.ghost.health - 4, "fireball damage")
	check(game.ghost_zone.cards.size(), 1, "the spell is gone")
	check(_drag(game, game.hand, 0, game.lane), true, "play a dragon")
	check(game.ghost.health, Cards.ALL.ghost.health - 6, "dragon damage")
	check(wisp.is_queued_for_deletion(), true, "the dragon killed the wisp")
	check(game.lane.cards[0].kind, "devil", "the devil is still first")
	check(_drag(game, game.lane, 0, game.ghost_zone), true, "a devil attacks at once")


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


## Thinking must pay off: a simple plan should do far better than random play, but not always win.
func test_battle_is_winnable_but_not_trivial() -> void:
	var random_wins := _count_wins(false)
	var planned_wins := _count_wins(true)
	print("    (battles won of 40: random %d, with a plan %d)" % [random_wins, planned_wins])
	if planned_wins < 28 or planned_wins == 40:
		failures.append("a simple plan won %d of 40" % planned_wins)
	if random_wins > planned_wins - 8:
		failures.append("random play won %d of 40, a plan only %d" % [random_wins, planned_wins])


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
	for card: CreatureCard in game.hand.cards + game.lane.cards:
		if not card.is_ready:
			continue
		if not card.is_on_board and not card.is_spell():
			options.append([card, game.lane, card.cost])
			continue
		for enemy in game.get_enemies():
			# Kill wisps where it costs little, and otherwise hit the ghost
			var is_wisp := enemy != game.ghost
			var is_good := is_wisp and card.attack >= enemy.health and card.kind != "spider"
			options.append([card, enemy.zone, 20 if is_good else (0 if is_wisp else 10)])
	if options.is_empty():
		return false
	var choice: Array = options.pick_random()
	if has_plan:
		for option: Array in options:
			if option[2] > choice[2]:
				choice = option
	return _drag(game, choice[0].zone, choice[0].zone.cards.find(choice[0]), choice[1])


func _open_solitaire(game_seed: int) -> Solitaire:
	seed(game_seed)
	var game: Solitaire = load("res://games/solitaire/solitaire.tscn").instantiate()
	add_child(game)
	return game


func _open_battle(game_seed: int) -> Battle:
	seed(game_seed)
	var game: Battle = load("res://games/battle/battle.tscn").instantiate()
	game.pause = 0.0
	add_child(game)
	return game


## Picks up a card and drops it somewhere in a zone, following the rules. Returns true if
## the move was allowed.
func _drag(game: Node, from: CardZone3D, index: int, to: CardZone3D) -> bool:
	var game_table: CardTable3D = game.table
	if not game_table.pick_up(from.cards[index]):
		return false
	var room := to.cards.size() - int(to == from)
	return game_table.drop_on(to, randi() % (room + 1))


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
	return _all_zones(game).reduce(func(sum, zone): return sum + zone.cards.size(), 0)


func _describe(game: Solitaire) -> String:
	var result := ""
	for zone in _all_zones(game):
		result += "\n%s:" % zone.name
		for card: PlayingCard in zone.cards:
			result += " %d-%d%s" % [card.suit, card.rank, "" if card.face_up else "x"]
	return result
