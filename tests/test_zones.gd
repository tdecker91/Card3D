extends "res://tests/test_case.gd"
## Zones and cards used from code, without the player.

const Spring := preload("res://addons/card_3d/internal/card_spring.gd")

var _log: PackedStringArray = []


func _record(zone: CardZone3D) -> void:
	zone.cards_added.connect(
		func(move): _log.append("%s+%s@%d" % [zone.name, names_of(move.cards), move.to_index])
	)
	zone.cards_removed.connect(func(move): _log.append("%s-%s" % [zone.name, names_of(move.cards)]))
	zone.cards_reordered.connect(
		func(move): _log.append("%s~%s@%d" % [zone.name, names_of(move.cards), move.to_index])
	)


func test_move_several_at_once() -> void:
	_record(hand)
	_record(pile)
	var cards: Array[CardNode3D] = [hand.get_card(3), hand.get_card(1)]
	pile.add_cards(cards)
	check(names(hand), "ACE", "hand")
	check(names(pile), "DB", "pile keeps the given order")
	check(_log, PackedStringArray(["Hand-DB", "Pile+DB@0"]), "signals")
	check(pile.get_card(0).get_parent(), pile, "parent")


func test_reading_the_cards() -> void:
	check(hand.get_card_count(), 5, "count")
	check(hand.get_card(0).name, "A", "first")
	check(hand.get_card(-1).name, "E", "-1 is the last")
	check(hand.get_card(-5).name, "A", "-5 is the first of five")
	check(hand.get_card(5), null, "past the end")
	check(hand.get_card(-6), null, "before the start")
	check(hand.get_card_index(hand.get_card(2)), 2, "index")
	var stranger := new_card("X")
	check(hand.get_card_index(stranger), -1, "a card from elsewhere")
	stranger.free()
	var copy := hand.get_cards()
	copy.clear()
	check(names(hand), "ABCDE", "changing the copy leaves the zone alone")


func test_reorder_and_set_order() -> void:
	_record(hand)
	hand.add_card(hand.get_card(0), 2)
	check(names(hand), "BCADE", "index does not count the moved card")
	var reversed := hand.get_cards()
	reversed.reverse()
	check(hand.set_order(reversed), true, "set_order")
	check(names(hand), "EDACB", "reversed")
	check(_log, PackedStringArray(["Hand~A@2", "Hand~EDACB@0"]), "signals")
	hand.set_order(hand.get_cards())
	check(_log.size(), 2, "no signal when nothing changes")


func test_invalid_moves_change_nothing() -> void:
	_record(hand)
	_record(pile)
	var a := hand.get_card(0)
	var twice: Array[CardNode3D] = [a, a]
	var one_bad: Array[CardNode3D] = [a, null]
	var just_a: Array[CardNode3D] = [a]
	var repeated: Array[CardNode3D] = [a, a, a, a, a]
	check(pile.add_card(a, 1), false, "index too high")
	check(pile.add_card(a, -2), false, "negative index")
	check(pile.add_card(null), false, "null")
	check(pile.add_cards(twice), false, "twice")
	check(pile.add_cards(one_bad), false, "one good, one bad")
	check(pile.remove_cards(just_a), false, "remove a stranger")
	check(hand.set_order(just_a), false, "incomplete order")
	check(hand.set_order(repeated), false, "repeated order")
	check(names(hand), "ABCDE", "hand")
	check(names(pile), "", "pile")
	check(_log.size(), 0, "signals")


func test_handlers_may_free_or_move() -> void:
	pile.cards_added.connect(
		func(move):
			for card in move.cards:
				card.free()
	)
	pile.add_cards(hand.get_cards().slice(0, 2))
	check(names(hand), "CDE", "hand")
	check(names(pile), "", "freed in the handler")

	var discard := new_zone("Discard", Vector3(8, 0, 0))
	table.add_child(discard)
	var middle := new_zone("Middle", Vector3(-8, 0, 0))
	table.add_child(middle)
	middle.cards_added.connect(func(move): discard.add_cards(move.cards))
	middle.add_card(hand.get_card(0))
	check(names(middle) + "/" + names(discard), "/C", "moved on in the handler")


func test_lost_cards_close_the_gap() -> void:
	_record(hand)
	hand.get_card(1).queue_free()
	await frames(2)
	check(names(hand), "ACDE", "freed")
	hand.get_card(0).reparent(self)
	await frames(1)
	check(names(hand), "CDE", "given another parent")
	check(_log.size(), 2, "signals")


func test_remove_and_clear() -> void:
	var a := hand.get_card(0)
	var place := a.global_position
	var just_a: Array[CardNode3D] = [a]
	check(hand.remove_cards(just_a), true, "removed")
	check(a.zone, null, "zone")
	check(a.get_parent(), null, "parent")
	check_near(a.position, place, 0.01, "keeps its place in the world")
	hand.clear()
	check(names(hand), "", "cleared")
	a.free()


func test_cards_fly_from_where_they_are() -> void:
	var a := hand.get_card(0)
	var before := a.global_position
	pile.rotation = Vector3(-1.0, 0.4, 0.2)
	pile.scale = Vector3.ONE * 1.5
	pile.add_card(a)
	check_near(pile.global_transform * a._spring.value, before, 0.01, "starts where it was")
	await settle()
	check_near(a.global_position, pile.global_position, 0.01, "arrives")

	var placed := new_card("X")
	placed.position = Vector3(5, 5, 5)
	hand.add_card(placed)
	check_near(hand.global_transform * placed._spring.value, Vector3(5, 5, 5), 0.01, "with a place")
	var plain := new_card("Y")
	hand.add_card(plain)
	check_near(plain.position, hand._slots[5].origin, 0.01, "new card without one")


func test_settled_once_per_trip() -> void:
	var count := [0]
	var a := hand.get_card(0)
	a.settled.connect(func(_card): count[0] += 1)
	pile.add_card(a)
	await settle()
	check(count[0], 1, "settled")
	check(a.is_processing_internal(), false, "asleep")
	pile.settle_time = 0.0
	pile.layout = CardPileLayout.new()
	hand.add_card(a)
	pile.add_card(a)
	await frames(2)
	check_near(a.global_position, pile.global_position, 0.001, "instant")


func test_stagger() -> void:
	pile.add_cards(hand.get_cards(), -1, 0.15)
	await get_tree().create_timer(0.1).timeout
	var waiting := pile.get_cards().filter(func(card): return card._time_until_move > 0.0)
	check(waiting.size(), 4, "cards still waiting")


func test_flip() -> void:
	var a := hand.get_card(0)
	a.face_up = false
	await settle()
	check(a.global_basis.z.dot(Vector3.BACK) < -0.99, true, "shows its back")
	a.face_up = true
	a.snap_to_target()
	check(a.global_basis.z.dot(Vector3.BACK) > 0.99, true, "snaps to its front")
	var down := new_card("X")
	down.face_up = false
	hand.add_card(down)
	check(down.global_basis.z.dot(Vector3.BACK) < -0.99, true, "starts on its back")


func test_layout_changes_move_cards() -> void:
	var layout := CardRowLayout.new()
	hand.layout = layout
	layout.gap = 2.0
	await settle()
	check_near(hand.get_card(4).position, Vector3(8.75, 0, 0.04), 0.01, "wider, up to max_width")
	layout.max_width = 1.0  # narrower than one card
	await settle()
	check(hand.get_card(4).position.is_finite(), true, "too narrow")


func test_zone_outside_the_tree() -> void:
	var zone := new_zone("Later", Vector3(0, 0, 0))
	zone.add_card(new_card("X"))
	zone.add_card(new_card("Y"))
	table.add_child(zone)
	await frames(1)
	check(names(zone), "XY", "cards")
	check_near(zone.get_card(0).position, Vector3(-1.5, 0, 0), 0.01, "in place")


func test_a_copy_of_a_zone_keeps_the_order() -> void:
	hand.add_child(Node3D.new())  # not a card, so it may be anywhere
	hand.add_card(hand.get_card(0))
	hand.add_cards([new_card("X"), new_card("Y")], 2)
	hand.add_card(hand.get_card(6), 0)
	check(names(hand), "ABCXYDE", "order")
	var mixed: Array[CardNode3D] = []
	for i: int in [4, 2, 0, 6, 1, 5, 3]:
		mixed.append(hand.get_card(i))
	hand.set_order(mixed)
	check(names(hand), "YCAEBDX", "mixed")
	var copy: CardZone3D = hand.duplicate()
	table.add_child(copy)
	check(names(copy), names(hand), "copy")


func test_a_new_card_size_spaces_the_cards_again() -> void:
	for card in hand.get_cards():
		card.size = Vector2(1, 2)
	await settle()
	check_near(hand.get_card(4).position, Vector3(3, 0, 0.04), 0.01, "closer together")


func test_spring_is_the_same_at_any_frame_rate() -> void:
	var ends: Array[Vector3] = []
	for fps: int in [24, 60, 144]:
		var spring := Spring.new()
		var highest := 0.0
		for i in fps:
			spring.advance(Vector3.RIGHT, 0.5, 0.08, 1.0 / fps)
			highest = maxf(highest, spring.value.x)
			if (i + 1) * 4 == fps:
				ends.append(spring.value)
		check(highest > 1.06 and highest < 1.085, true, "overshoot at %d fps, %f" % [fps, highest])
	check_near(ends[0], ends[2], 0.001, "same place after a quarter of a second")


## Godot calls only the last _ready and _process in a chain of scripts, so ours must not be there.
func test_games_can_have_their_own_ready_and_process() -> void:
	var script := GDScript.new()
	script.source_code = """extends CardNode3D
var count := 0
func _ready(): pass
func _process(_delta): count += 1
"""
	script.reload()
	var card: CardNode3D = script.new()
	card.face_up = false
	card.position = Vector3(9, 0, 0)
	pile.add_card(card)
	check(card._flip_amount, 1.0, "starts face down")
	await settle()
	check_near(card.position, Vector3.ZERO, 0.01, "arrived")
	check(card.is_processing_internal(), false, "asleep")
	var count: int = card.count
	await frames(2)
	check(card.count > count, true, "the game's _process still runs")


func test_a_table_can_have_its_own_ready_and_process() -> void:
	var script := GDScript.new()
	script.source_code = "extends CardTable3D\nfunc _ready(): pass\nfunc _process(_delta): pass\n"
	script.reload()
	var zone := new_zone("Other", Vector3.ZERO)
	zone.add_card(new_card("X"))
	table.queue_free()
	await frames(1)
	table = script.new()
	table.add_child(zone)
	add_child(table)
	await frames(2)
	move_mouse(over(zone.get_card(0)))
	await frames(3)
	check(zone.get_card(0)._is_hovered, true, "hover")
