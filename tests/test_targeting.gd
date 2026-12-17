extends "res://tests/test_case.gd"
## Dropping cards on a card, in a zone whose drop mode is TARGET, as an attack or a spell.

var _events: PackedStringArray = []
var _targeted: Array[CardMove] = []


## The pile holds X, Y and Z, and the hand's cards are aimed at them.
func set_up() -> void:
	await super()
	pile.rules = CardZoneRules.new()
	pile.rules.drop_mode = CardZoneRules.DropMode.TARGET
	pile.add_cards([new_card("X"), new_card("Y"), new_card("Z")])
	table.cards_moved.connect(func(move): _events.append("moved " + names_of(move.cards)))
	table.drop_rejected.connect(func(move): _events.append("rejected " + names_of(move.cards)))
	table.cards_targeted.connect(
		func(move):
			_targeted.append(move)
			_events.append("targeted %s at %s" % [names_of(move.cards), move.target_card.name])
	)
	await settle()


func test_a_drop_on_a_card_targets_it_and_moves_nothing() -> void:
	var targets: PackedStringArray = []
	table.drag_target_changed.connect(
		func(zone, is_allowed, card):
			if zone == pile:
				targets.append("%s %s" % [card.name if card else &"none", is_allowed])
	)
	var card := hand.get_card(1)
	var home := card.global_position
	await drag(over(card), over(pile.get_card(1)))
	check(shown(pile), "XYZ", "no gap opens")
	check(hand._is_previewing, false, "the hand keeps the card's place")
	move_mouse(over(pile.get_card(2)))
	await frames(2)
	check(targets, PackedStringArray(["Y true", "Z true"]), "told about each card")
	release(over(pile.get_card(2)))
	check(_events, PackedStringArray(["targeted B at Z"]), "signals")
	check(names(hand) + "|" + names(pile), "ABCDE|XYZ", "nothing moved")
	var move := _targeted[0]
	check(move.to_zone, pile, "to zone")
	check(move.to_index, -1, "no index")
	check(move.from_indices, PackedInt32Array([1]), "from")
	check(move.by_player, true, "by player")
	await settle()
	check_near(card.global_position, home, 0.01, "the card flies home")


func test_between_cards_is_refused() -> void:
	var allowed: Array[bool] = []
	table.drag_target_changed.connect(
		func(zone, is_allowed, card):
			if zone == pile:
				allowed.append(is_allowed and card != null)
	)
	var beside := pile.global_transform * pile._slots[2] * Vector3(1.6, 0, 0)
	await drag_and_drop(over(hand.get_card(0)), on_screen(beside))
	check(allowed, [false], "not allowed")
	check(_events, PackedStringArray(["rejected A"]), "rejected")
	check(names(hand) + "|" + names(pile), "ABCDE|XYZ", "nothing moved")


func test_rules_decide_which_cards_can_be_hit() -> void:
	pile.rules = NotZRules.new()
	await drag_and_drop(over(hand.get_card(0)), over(pile.get_card(2)))
	check(_events, PackedStringArray(["rejected A"]), "Z cannot be hit")
	_events.clear()
	await drag_and_drop(over(hand.get_card(0)), over(pile.get_card(0)))
	check(_events, PackedStringArray(["targeted A at X"]), "X can")


func test_the_mode_can_depend_on_the_cards() -> void:
	pile.rules = SpellRules.new()
	await drag_and_drop(over(hand.get_card(0)), over(pile.get_card(1)))
	check(_events, PackedStringArray(["targeted A at Y"]), "A is a spell")
	_events.clear()
	await drag_and_drop(over(hand.get_card(1)), over(pile.get_card(1)))
	check(_events, PackedStringArray(["moved B"]), "B is a creature")
	check(names(pile).length(), 4, "B went in")


func test_from_code() -> void:
	check(table.pick_up(hand.get_card(0)), true, "picked up")
	check(table.drop_on(pile), false, "drop_on is for zones that take cards in")
	check(table.is_dragging(), true, "still held")
	check(table.drop_on_card(pile.get_card(1)), true, "aimed")
	check(_events, PackedStringArray(["targeted A at Y"]), "signals")
	check(table.is_dragging(), false, "let go")
	table.pick_up(hand.get_card(0))
	check(table.drop_on_card(hand.get_card(2)), false, "the hand takes cards in")
	check(table.drop_on_card(hand.get_card(0)), false, "a held card")
	table.cancel_drag()
	check(names(hand) + "|" + names(pile), "ABCDE|XYZ", "nothing moved")


func test_aiming_within_the_same_zone() -> void:
	hand.rules = CardZoneRules.new()
	hand.rules.drop_mode = CardZoneRules.DropMode.TARGET
	await drag_and_drop(over(hand.get_card(0)), over(hand.get_card(3)))
	check(_events, PackedStringArray(["targeted A at D"]), "signals")
	check(names(hand), "ABCDE", "same order")


func test_a_target_that_goes_away_during_the_drag() -> void:
	await drag(over(hand.get_card(0)), over(pile.get_card(1)))
	var spot := over(pile.get_card(1))
	pile.get_card(1).free()
	await frames(2)
	check(table._target_card, null, "forgotten")
	release(spot)
	check(_events.size() == 1 and not _events[0].begins_with("targeted"), true, "not targeted")
	check_idle()


func test_undo_does_nothing() -> void:
	await drag_and_drop(over(hand.get_card(0)), over(pile.get_card(1)))
	pile.get_card(1).free()
	check(_targeted[0].undo(), true, "nothing to undo")
	check(names(hand) + "|" + names(pile), "ABCDE|XZ", "unchanged")


func check_idle() -> void:
	check(table.is_dragging(), false, "dragging")
	for zone in table._zones:
		check(zone._is_previewing, false, "preview")


class NotZRules:
	extends CardZoneRules

	func _init() -> void:
		drop_mode = DropMode.TARGET

	func can_accept(move: CardMove) -> bool:
		return super(move) and move.target_card.name != "Z"


## A is a spell that aims at cards. The others are creatures that go in.
class SpellRules:
	extends CardZoneRules

	func get_drop_mode(move: CardMove) -> DropMode:
		return DropMode.TARGET if move.cards[0].name == "A" else DropMode.INSERT
