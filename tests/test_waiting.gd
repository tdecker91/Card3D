extends "res://tests/test_case.gd"
## Drops that wait for an answer, for online games. See CardTable3D.postpone_move.

var requests: Array[CardMove] = []
var is_postponing := true
var events: PackedStringArray = []


func set_up() -> void:
	await super()
	table.move_requested.connect(
		func(move):
			events.append("requested")
			if is_postponing:
				requests.append(move)
				table.postpone_move(move)
	)
	table.cards_moved.connect(func(_move): events.append("moved"))
	table.drop_rejected.connect(func(_move): events.append("rejected"))
	table.drag_ended.connect(func(_cards): events.append("ended"))


func test_a_drop_waits_where_it_was_dropped() -> void:
	var card := hand.cards[1]
	await drag_and_drop(over(card), on_screen(pile.global_position))
	check(events, PackedStringArray(["requested", "ended"]), "events")
	check(names(hand), "ABCDE", "nothing has changed yet")
	check(names(pile), "", "nothing has arrived yet")
	for i in 30:
		await frames(1)
		if card.global_position.z < pile.global_position.z - 0.001:
			failures.append("sinks through the pile as it lands")
			break
	await settle()
	check_near(card.global_position, pile.global_position, 0.01, "waits in the pile")
	check(hand._slots.size(), 4, "the hand has closed the gap")


func test_confirm_commits_without_moving_the_card() -> void:
	var card := hand.cards[1]
	await drag_and_drop(over(card), on_screen(pile.global_position))
	await settle()
	var place := card.global_position
	check(table.confirm_move(requests[0]), true, "confirmed")
	check(names(hand) + "|" + names(pile), "ACDE|B", "committed")
	check_near(card.global_position, place, 0.01, "stays where it is")
	check(events, PackedStringArray(["requested", "ended", "moved"]), "events")
	check(table.confirm_move(requests[0]), false, "only once")


func test_reject_sends_the_cards_home() -> void:
	await settle()
	var card := hand.cards[1]
	var home := card.global_position
	await drag_and_drop(over(card), on_screen(pile.global_position))
	await settle()
	table.reject_move(requests[0])
	check(events, PackedStringArray(["requested", "ended", "rejected"]), "events")
	await settle()
	check_near(card.global_position, home, 0.01, "back home")
	check(names(hand), "ABCDE", "hand")
	check(table.pick_up(card), true, "can be picked up again")


func test_an_answer_can_come_at_once() -> void:
	table.move_requested.connect(func(move): table.confirm_move(move))
	await drag_and_drop(over(hand.cards[0]), on_screen(pile.global_position))
	check(names(pile), "A", "pile")
	check(events, PackedStringArray(["requested", "moved", "ended"]), "events")


func test_a_move_nobody_postpones_is_made_at_once() -> void:
	_request(hand.cards[0], pile)
	is_postponing = false
	_request(hand.cards[1], pile, 0)
	check(names(hand) + "|" + names(pile), "ACDE|B", "made")
	check(names_of(pile._view), "BA", "in front of the card that waits")
	check(
		events, PackedStringArray(["requested", "ended", "requested", "moved", "ended"]), "events"
	)
	check(table.confirm_move(requests[0]), true, "the first")
	check(names(pile), "BA", "pile")


func test_waiting_cards_stay_put_but_others_can_move() -> void:
	_request(hand.cards[0], pile)
	check(table.pick_up(requests[0].cards[0]), false, "pick up a waiting card")
	await settle()
	await drag(on_screen(pile.global_position), on_screen(Vector3.ZERO))
	check(table.is_dragging(), false, "drag a waiting card")
	release(on_screen(Vector3.ZERO))

	_request(hand.cards[1], pile)
	check(requests.size(), 2, "requests")
	check(names_of(pile._view), "AB", "both wait in the pile")


func test_two_moves_can_be_answered_in_any_order() -> void:
	_request(hand.cards[0], pile)
	_request(hand.cards[1], pile)
	_request(hand.cards[2], pile)
	check(table.confirm_move(requests[1]), true, "the second")
	check(names_of(pile._view), "ABC", "still looks the same")
	table.reject_move(requests[2])
	check(table.confirm_move(requests[0]), true, "the first")
	check(names(pile), "AB", "pile")
	check(names(hand), "CDE", "hand")


func test_drops_between_waiting_cards_use_the_real_order() -> void:
	pile.add_cards([new_card("X"), new_card("Y")])
	_request(hand.cards[0], pile, 1)
	check(names_of(pile._view), "XAY", "A waits in the middle")
	await settle()
	var after_y := pile._slots[2].origin + Vector3(1.5, 0, 0)
	await drag_and_drop(over_view(hand, 0), on_screen(pile.global_transform * after_y))
	check(requests[1].to_index, 3, "counted as if A had arrived")
	table.confirm_move(requests[1])
	check(names(pile), "XYB", "confirmed first")
	table.confirm_move(requests[0])
	check(names(pile), "XAYB", "confirmed last")


func test_a_card_dropped_in_front_of_a_waiting_one_stays_in_front() -> void:
	_request(hand.cards[0], pile)
	_request(hand.cards[1], pile, 0)
	check(names_of(pile._view), "BA", "shown")
	check(table.confirm_move(requests[1]), true, "the second")
	check(names_of(pile._view), "BA", "still in front")
	check(table.confirm_move(requests[0]), true, "the first")
	check(names(pile), "BA", "pile")


func test_reordering_waits_too() -> void:
	_request(hand.cards[0], hand, 2)
	check(names(hand), "ABCDE", "not yet")
	check(names_of(hand._view), "BCADE", "shown")
	table.confirm_move(requests[0])
	check(names(hand), "BCADE", "now")


func test_a_waiting_card_that_disappears_ends_the_wait() -> void:
	hand.rules = TakeAll.new()
	_request(hand.cards[2], pile)
	check(requests[0].cards.size(), 3, "three cards wait")
	hand.cards[3].queue_free()
	await frames(2)
	check(names(hand), "ABCE", "the others are home")
	check(pile._view.size(), 0, "nothing waits in the pile")
	check(table.confirm_move(requests[0]), false, "too late")
	check(table.pick_up(hand.cards[2]), true, "the rest can be picked up")


func test_code_can_take_a_waiting_card_elsewhere() -> void:
	var other := new_zone("Other", Vector3(12, 0, 0))
	table.add_child(other)
	var card := hand.cards[0]
	_request(card, pile)
	other.add_card(card)
	check(names(other), "A", "moved by code")
	check(table.confirm_move(requests[0]), false, "too late")
	check(names(other), "A", "left alone")


func test_zones_may_change_while_waiting() -> void:
	pile.add_cards([new_card("X"), new_card("Y")])
	_request(hand.cards[0], pile, 2)
	pile.cards[0].free()
	hand.add_card(new_card("Z"), 0)
	check(table.confirm_move(requests[0]), true, "confirmed")
	check(names(pile), "YA", "goes on the end, as before")
	check(names(hand), "ZBCDE", "hand")


func test_removing_the_zone_ends_the_wait() -> void:
	_request(hand.cards[0], pile)
	pile.queue_free()
	await frames(2)
	check(names_of(hand._view), "ABCDE", "back in the hand")
	check(table.confirm_move(requests[0]), false, "too late")


func test_an_answer_during_the_next_drag() -> void:
	_request(hand.cards[0], pile)
	await settle()
	await drag(over_view(hand, 0), on_screen(pile.global_position + Vector3(1.5, 0, 0)))
	check(shown(pile), "A_", "a gap beside the waiting card")
	table.reject_move(requests[0])
	await frames(2)
	check(table.is_dragging(), true, "still dragging")
	check(shown(pile), "_", "only the gap is left")
	release(on_screen(pile.global_position))
	table.confirm_move(requests[1])
	check(names(pile), "B", "pile")


func test_confirming_at_an_impossible_place_sends_the_card_home() -> void:
	await settle()
	var card := hand.cards[1]
	var home := card.global_position
	_request(card, pile)
	check(table.confirm_move(requests[0], 5), false, "there is no place 5")
	check(events, PackedStringArray(["requested", "ended", "rejected"]), "events")
	check(names(hand) + "|" + names(pile), "ABCDE|", "nothing moved")
	await settle()
	check_near(card.global_position, home, 0.01, "back home")
	check(table.pick_up(card), true, "can be picked up again")


func test_confirming_a_reorder_at_the_original_place() -> void:
	_request(hand.cards[0], hand, 3)
	check(table.confirm_move(requests[0], 0), true, "confirmed")
	check(names_of(hand._view), "ABCDE", "shown")
	await settle()
	check_near(hand.cards[0].position, Vector3(-6, 0, 0), 0.01, "A is first on screen")


func test_capacity_counts_waiting_cards() -> void:
	pile.rules = CardZoneRules.new()
	pile.rules.capacity = 1
	_request(hand.cards[0], pile)
	table.pick_up(hand.cards[1])
	check(table.drop_on(pile), false, "the place is taken by A, which waits")
	check(requests.size(), 1, "requests")
	table.confirm_move(requests[0])

	# B may have to come back, so its place is not free yet
	hand.rules = pile.rules.duplicate()
	hand.rules.capacity = 4
	pile.rules.capacity = 0
	_request(hand.cards[0], pile)
	table.pick_up(pile.cards[0])
	check(table.drop_on(hand), false, "the hand is full until B has left")


func test_a_waiting_card_stays_when_its_old_zone_moves() -> void:
	var card := hand.cards[1]
	_request(card, pile)
	await settle()
	var count := [0]
	card.settled.connect(func(_card): count[0] += 1)
	for i in 10:
		hand.position += Vector3(0.6, 0.1, 0)
		hand.rotation.y += 0.05
		await frames(2)
		check_near(card.global_position, pile.global_position, 0.01, "stays, step %d" % i)
	check(count[0], 0, "not a trip")
	pile.position.x -= 3.0
	await frames(2)
	check_near(card.global_position, pile.global_position, 0.01, "goes along with the new zone")
	var place := card.global_position
	table.confirm_move(requests[0])
	check_near(card.global_position, place, 0.01, "no jump when confirmed")


func test_zones_that_move_and_change_in_the_same_frame() -> void:
	_request(hand.cards[1], pile)
	_request(hand.cards[2], pile)
	await settle()
	var b := requests[0].cards[0]
	var c := requests[1].cards[0]
	hand.position.x += 5.0
	pile.add_card(new_card("X"), 0)
	await settle()
	check_near(b.global_position, Vector3(-3, 4, 0), 0.01, "B beside the new card")
	var place := b.global_position
	hand.position.x -= 3.0
	table.confirm_move(requests[0])
	check_near(b.global_position, place, 0.01, "B does not jump when confirmed")
	place = c.global_position
	hand.position.x -= 2.0
	table.reject_move(requests[1])
	check_near(c.global_position, place, 0.01, "C does not jump when refused")
	await settle()
	check_near(c.global_position, Vector3(-1.5, -3, 0.01), 0.01, "C is home")


func test_a_card_lands_in_a_zone_that_moves() -> void:
	_request(hand.cards[1], pile)
	for i in 10:
		hand.position.x += 0.5
		pile.position.x -= 0.5
		await frames(1)
	await settle()
	check_near(requests[0].cards[0].global_position, pile.global_position, 0.01, "landed")


## Whatever the order of drops, answers and interference, no card may be lost or shown twice.
func test_random_moves_and_answers_keep_every_card() -> void:
	seed(7)
	var third := new_zone("Third", Vector3(0, 0, 0))
	table.add_child(third)
	var zones: Array[CardZone3D] = [hand, pile, third]
	for step in 1500:
		is_postponing = step % 5 != 0
		var zone: CardZone3D = zones.pick_random()
		var to: CardZone3D = zones.pick_random()
		match randi() % 6:
			0, 1, 2:
				if not zone.cards.is_empty():
					var card: CardNode3D = zone.cards.pick_random()
					if table.pick_up(card):
						var room := to.cards.size() - int(to == zone)
						table.drop_on(to, randi() % (room + 1))
			3:
				if not requests.is_empty():
					var move: CardMove = requests.pop_at(randi() % requests.size())
					var others := move.to_zone._cards.filter(func(c): return not move.cards.has(c))
					var places := [CardTable3D.AS_SHOWN, randi() % (others.size() + 1)]
					table.confirm_move(move, places.pick_random())
			4:
				if not requests.is_empty():
					table.reject_move(requests.pop_at(randi() % requests.size()))
			5:
				if not zone.cards.is_empty() and step % 4 == 0:
					to.add_card(zone.cards.pick_random())
		var real := ""
		var seen := ""
		for any_zone in zones:
			real += names(any_zone)
			seen += names_of(any_zone._view)
			if any_zone._view.size() != any_zone._slots.size():
				failures.append("step %d: %s has the wrong slots" % [step, any_zone.name])
				return
			if any_zone._view != table._get_view(any_zone):
				failures.append("step %d: %s shows an old order" % [step, any_zone.name])
				return
			for i in any_zone._view.size():
				var card: CardNode3D = any_zone._view[i]
				var goal: Vector3 = any_zone.global_transform * any_zone._slots[i].origin
				if not (card.zone.global_transform * card._target.origin).is_equal_approx(goal):
					failures.append("step %d: %s is not going to its place" % [step, card.name])
					return
		if _sorted(real) != "ABCDE" or _sorted(seen) != "ABCDE":
			failures.append("step %d: cards %s, shown %s" % [step, real, seen])
			return
	for move in requests:
		table.reject_move(move)
	for any_zone in zones:
		check(names_of(any_zone._view), names(any_zone), "shown and real agree at the end")


func over_view(zone: CardZone3D, index: int) -> Vector2:
	return on_screen(zone.global_transform * zone._slots[index] * GRIP)


func _request(card: CardNode3D, to: CardZone3D, index: int = -1) -> void:
	check(table.pick_up(card), true, "pick up " + card.name)
	check(table.drop_on(to, index), true, "ask to move " + card.name)


func _sorted(text: String) -> String:
	var letters := Array(text.split(""))
	letters.sort()
	return "".join(letters)


class TakeAll:
	extends CardZoneRules

	func get_dragged_cards(card: CardNode3D, zone: CardZone3D) -> Array[CardNode3D]:
		return zone.cards.slice(zone.cards.find(card))
