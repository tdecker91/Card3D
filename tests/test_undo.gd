extends "res://tests/test_case.gd"
## Taking a move back with CardMove.undo, as an online game does when the server refuses it.

var moves: Array[CardMove] = []


func set_up() -> void:
	await super()
	table.cards_moved.connect(func(move): moves.append(move))


func test_a_drop_is_made_at_once_and_can_be_undone() -> void:
	await settle()
	var card := hand.get_card(1)
	var home := card.global_position
	await drag_and_drop(over(card), on_screen(pile.global_position))
	check(names(hand) + "|" + names(pile), "ACDE|B", "made at once")
	check(moves.size(), 1, "reported")

	var added: Array[CardMove] = []
	hand.cards_added.connect(func(move): added.append(move))
	check(moves[0].undo(), true, "undone")
	check(names(hand) + "|" + names(pile), "ABCDE|", "back home")
	check(added.size(), 1, "the hand reports it")
	check(added[0].by_player, false, "as a move made by code")
	await settle()
	check_near(card.global_position, home, 0.01, "flies back to its place")


func test_several_cards_go_back_to_their_own_places() -> void:
	var move := _capture(pile.cards_added)
	pile.add_cards([hand.get_card(1), hand.get_card(3)])
	check(names(hand), "ACE", "moved")
	check(move[0].undo(), true, "undone")
	check(names(hand) + "|" + names(pile), "ABCDE|", "each in its place")


func test_a_reorder_can_be_undone() -> void:
	var move := _capture(hand.cards_reordered)
	hand.add_card(hand.get_card(0), 2)
	check(names(hand), "BCADE", "reordered")
	check(move[0].undo(), true, "undone")
	check(names(hand), "ABCDE", "as before")


func test_cards_that_moved_on_are_left_alone() -> void:
	var other := new_zone("Other", Vector3(12, 0, 0))
	table.add_child(other)
	var move := _capture(pile.cards_added)
	pile.add_cards([hand.get_card(3), hand.get_card(4)])
	other.add_card(pile.get_card(0))
	check(move[0].undo(), false, "not all of it")
	check(names(hand) + "|" + names(pile) + "|" + names(other), "ABCE||D", "only E came back")


func test_freed_cards_are_left_alone() -> void:
	var move := _capture(pile.cards_added)
	pile.add_cards([hand.get_card(1), hand.get_card(3)])
	pile.get_card(1).free()
	check(move[0].undo(), false, "not all of it")
	check(names(hand) + "|" + names(pile), "ABCE|", "B came back")


func test_undo_does_not_ask_the_rules() -> void:
	hand.rules = CardZoneRules.new()
	hand.rules.allow_drop = false
	await drag_and_drop(over(hand.get_card(0)), on_screen(pile.global_position))
	check(moves[0].undo(), true, "undone")
	check(names(hand), "ABCDE", "back, though the player could not drop it there")


## Keeps the moves that [param signal_to_watch] reports.
func _capture(signal_to_watch: Signal) -> Array[CardMove]:
	var list: Array[CardMove] = []
	signal_to_watch.connect(func(move): list.append(move))
	return list
