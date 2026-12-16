extends "res://tests/test_case.gd"
## The player moving cards. Covers the regression list in docs/AUDIT.md.

const EMPTY := Vector2(60, 330)

var _moves: Array[CardMove] = []
var _events: PackedStringArray = []


func set_up() -> void:
	await super()
	table.drag_started.connect(func(cards): _events.append("start " + names_of(cards)))
	table.drag_ended.connect(func(cards): _events.append("end " + names_of(cards)))
	table.drop_rejected.connect(func(move): _events.append("rejected " + names_of(move.cards)))
	table.cards_moved.connect(
		func(move):
			_moves.append(move)
			_events.append("moved " + names_of(move.cards))
	)


func check_idle(what: String) -> void:
	check(table.is_dragging(), false, what + ": dragging")
	check(table._held.size(), 0, what + ": held cards")
	for zone in table._zones:
		check(zone._is_previewing, false, what + ": preview")
		for card in zone.get_cards():
			check(card._is_held, false, what + ": held flag")


func test_drag_to_another_zone() -> void:
	await drag_and_drop(over(hand.get_card(1)), on_screen(pile.global_position))
	check(names(hand), "ACDE", "hand")
	check(names(pile), "B", "pile")
	check(_events, PackedStringArray(["start B", "moved B", "end B"]), "signals")
	check(_moves[0].by_player, true, "by player")
	check(_moves[0].from_indices, PackedInt32Array([1]), "from")
	check_idle("after")


func test_reorder_to_every_place() -> void:
	pile.visible = false
	var turned := Basis.from_euler(Vector3(-0.7, 0.3, 0.2)).scaled(Vector3.ONE * 0.8)
	for at: Transform3D in [hand.transform, Transform3D(turned, Vector3(3, 1, -2))]:
		hand.transform = at
		for from in 5:
			for to in 5:
				hand.set_order(_sorted())
				var card := hand.get_card(from)
				var end := hand.global_transform * hand._slots[to] * GRIP
				await drag_and_drop(over(card), on_screen(end))
				check(hand.get_card_index(card), to, "from %d to %d" % [from, to])


func test_insert_at_every_place() -> void:
	for layout: CardZoneLayout in _all_layouts():
		hand.layout = layout
		if layout is CardCascadeLayout:
			hand.position.y = 1.0
			pile.position = Vector3(8, 0, 0)
		for to in 5:
			hand.set_order(_sorted())
			var places := hand._get_slots_for(hand.get_cards())
			var card := hand.get_card(0)
			pile.add_card(card)
			var end := hand.global_transform * places[to].origin + GRIP
			await drag_and_drop(over(card), on_screen(end))
			check(hand.get_card_index(card), to, "%s, place %d" % [layout, to])
			hand.add_card(card)


func test_tiny_movement_changes_nothing() -> void:
	hand.position.y = 0.0
	pile.visible = false
	camera.position.z = 11.0
	for layout: CardZoneLayout in _all_layouts():
		hand.layout = layout
		for card in hand.get_cards():
			for offset: Vector2 in [
				Vector2(11, 0), Vector2(-11, 0), Vector2(0, 11), Vector2(0, -11)
			]:
				# The corner of the card that is always visible
				var from := over(card, Vector3(-1.1, 1.55, 0))
				press(from)
				move_mouse(from + offset)
				check(table._held, [card] as Array[CardNode3D], "picked the right card")
				release(from + offset)
				check(names(hand), "ABCDE", "%s %s %s" % [layout, card.name, offset])
	check(_moves.size(), 0, "moves")


func test_click() -> void:
	var log := []
	hand.get_card(2).clicked.connect(func(card): log.append(card.name))
	hand.clicked.connect(func(zone): log.append(zone.name))
	pile.clicked.connect(func(zone): log.append(zone.name))
	var at := over(hand.get_card(2))
	press(at)  # all within one frame
	move_mouse(at + Vector2(4, 3))
	release(at + Vector2(4, 3))
	check(log, [&"C", &"Hand"], "card")
	press(on_screen(pile.global_position))
	release(on_screen(pile.global_position))
	check(log, [&"C", &"Hand", &"Pile"], "empty zone")
	press(EMPTY)
	release(EMPTY)
	check(log.size(), 3, "nothing there")
	check(_events.size(), 0, "no drag")
	check_idle("after")


func test_flick_within_one_frame() -> void:
	var from := over(hand.get_card(0))
	var to := on_screen(pile.global_position)
	press(from)
	move_mouse(to)
	release(to)
	check(names(pile), "A", "dropped")


func test_release_over_nothing() -> void:
	await drag(over(hand.get_card(1)), EMPTY)
	check(shown(hand), "ABCDE", "its place stays open")
	release(EMPTY)
	check(names(hand), "ABCDE", "hand")
	check(_events, PackedStringArray(["start B", "end B"]), "signals")
	check_idle("after")
	await settle()
	check_near(hand.get_card(1).position, hand._slots[1].origin, 0.01, "back in its place")


func test_preview() -> void:
	pile.add_card(new_card("X"))
	pile.add_card(new_card("Y"))
	await drag(over(hand.get_card(1)), on_screen(pile.global_position + GRIP))
	check(shown(pile), "X_Y", "gap")
	check(shown(hand), "ACDE", "hand closes up")
	check(names(hand), "ABCDE", "nothing has changed yet")
	move_mouse(EMPTY)
	await frames(1)
	check(shown(pile), "XY", "gap closes")


func test_held_card_stays_under_the_pointer() -> void:
	var layout := CardFanLayout.new()
	layout.card_angle = 11.0
	hand.layout = layout
	pile.rotation.x = -0.9
	var card := hand.get_card(0)
	for to: Vector2 in [EMPTY, on_screen(pile.global_position)]:
		await drag(over(card), to)
		await settle()
		var miss := on_screen(card.global_transform * GRIP).distance_to(to)
		check(miss < 1.0, true, "grip under the pointer, off by %f" % miss)
		check(
			card.global_basis.z.dot(table._get_hold_plane().basis.z) > 0.999,
			true,
			"lies like the zone"
		)
		table.cancel_drag()


func test_no_jump_when_grabbed_or_crossing() -> void:
	hand.layout = CardFanLayout.new()
	pile.rotation.x = -0.6
	await settle()
	var card := hand.get_card(0)
	var from := over(card)
	var to := on_screen(pile.global_position)
	press(from)
	var last := card.global_position
	var biggest := 0.0
	for i in 90:
		move_mouse(from.lerp(to, minf(i / 80.0, 1.0)))
		await frames(1)
		biggest = maxf(biggest, card.global_position.distance_to(last))
		last = card.global_position
	check(biggest < 0.8, true, "biggest step in a frame, %f" % biggest)


func test_rules() -> void:
	pile.rules = CardZoneRules.new()
	pile.rules.capacity = 1
	var up := on_screen(pile.global_position)
	await drag_and_drop(over(hand.get_card(0)), up)
	await drag(over(hand.get_card(0)), up)
	check(shown(pile), "A", "no gap in a full zone")
	release(up)
	check(names(hand) + "/" + names(pile), "BCDE/A", "full")
	check(_events[-2], "rejected B", "rejected")
	check_idle("after")

	hand.rules = CardZoneRules.new()
	hand.rules.allow_reorder = false
	_events.clear()
	await drag_and_drop(over(hand.get_card(0)), over(hand.get_card(3)))
	check(names(hand), "BCDE", "no reorder")
	check(_events, PackedStringArray(["start B", "end B"]), "putting it back is no rejection")

	hand.rules.allow_drag = false
	var clicks := [0]
	hand.get_card(0).clicked.connect(func(_card): clicks[0] += 1)
	await drag_and_drop(over(hand.get_card(0)), up)
	press(over(hand.get_card(0)))
	release(over(hand.get_card(0)))
	check(clicks[0], 1, "can still be clicked")
	check(_events.size(), 2, "no drag")


func test_drag_a_run() -> void:
	hand.rules = RunRules.new()
	hand.layout = CardCascadeLayout.new()
	hand.position = Vector3(-4, 1, 0)
	pile.layout = CardCascadeLayout.new()
	pile.position = Vector3(4, 1, 0)
	pile.add_card(new_card("X"))
	await frames(1)
	var edge := Vector3(0.1, 1.5, 0)
	var to := over(pile.get_card(0), edge) + Vector2(0, 25)
	await drag(over(hand.get_card(2), edge), to)
	check(shown(pile), "X___", "room for all")
	await settle()
	var gap := hand.get_card(3).global_position - hand.get_card(2).global_position
	check_near(gap, Vector3(0, -0.8, 0.01), 0.01, "held together")
	release(to)
	check(names(hand) + "/" + names(pile), "AB/XCDE", "moved together")
	check(_moves.size(), 1, "one move")


func test_held_card_lost() -> void:
	var up := on_screen(pile.global_position)
	await drag(over(hand.get_card(1)), up)
	hand.get_card(1).free()
	check_idle("freed")
	release(up)
	check(names(hand), "ACDE", "hand")

	await drag(over(hand.get_card(1)), up)
	hand.get_card(1).queue_free()
	release(up)
	await frames(2)
	check_idle("queue_free")
	check(names(hand) + "/" + names(pile), "ADE/", "not dropped")

	await drag(over(hand.get_card(0)), EMPTY)
	pile.add_card(hand.get_card(0))
	check_idle("moved by the game")
	release(EMPTY)
	check(names(hand) + "/" + names(pile), "DE/A", "the game wins")


func test_zone_or_table_lost() -> void:
	var up := on_screen(pile.global_position)
	await drag(over(hand.get_card(1)), up)
	pile.free()
	await frames(2)
	check(table.is_dragging(), true, "target gone, still held")
	release(up)
	check(names(hand), "ABCDE", "goes home")
	await drag(over(hand.get_card(1)), EMPTY)
	hand.queue_free()
	await frames(2)
	check_idle("source gone")
	release(EMPTY)

	var zone := new_zone("New", Vector3.ZERO)
	table.add_child(zone)
	zone.add_card(new_card("X"))
	await drag(over(zone.get_card(0)), EMPTY)
	table.free()
	await frames(2)
	release(EMPTY)


func test_handlers_may_free_and_move() -> void:
	var up := on_screen(pile.global_position)
	pile.cards_added.connect(func(move): move.cards[0].free())
	await drag_and_drop(over(hand.get_card(0)), up)
	check(names(hand) + "/" + names(pile), "BCDE/", "freed by the zone's handler")
	check_idle("after")
	table.drop_rejected.connect(func(move): hand.remove_cards(move.cards))
	pile.rules = CardZoneRules.new()
	pile.rules.allow_drop = false
	var b := hand.get_card(0)
	await drag_and_drop(over(b), up)
	check(names(hand), "CDE", "removed by the table's handler")
	b.free()


func test_drag_target_changed() -> void:
	var targets: PackedStringArray = []
	table.drag_target_changed.connect(
		func(zone, is_allowed, _card):
			targets.append("%s %s" % [zone.name if zone else &"none", is_allowed])
	)
	table.drag_ended.connect(func(_cards): targets.append("end"))
	var up := on_screen(pile.global_position)

	await drag(over(hand.get_card(1)), over(hand.get_card(2)))
	move_mouse(up)
	await frames(2)
	move_mouse(up + Vector2(5, 0))
	await frames(2)
	check(targets, PackedStringArray(["Hand true", "Pile true"]), "once for each zone")
	release(up)
	check(targets.slice(2), PackedStringArray(["none false", "end"]), "dropped")

	targets.clear()
	pile.rules = CardZoneRules.new()
	pile.rules.allow_drop = false
	await drag(over(hand.get_card(1)), up)
	check(targets[-1], "Pile false", "refused")
	pile.rules.allow_drop = true
	pile.add_card(new_card("X"))  # so that the rules are asked again
	await frames(2)
	check(targets[-1], "Pile true", "allowed after all")
	pile.free()
	await frames(2)
	check(targets[-1], "none false", "zone gone")
	var count := targets.size()
	table.cancel_drag()
	check(targets.slice(count), PackedStringArray(["end"]), "not told twice")


func test_handlers_may_cancel_when_the_target_changes() -> void:
	table.drag_target_changed.connect(
		func(zone, _is_allowed, _card):
			if zone == pile:
				table.cancel_drag()
	)
	await drag_and_drop(over(hand.get_card(1)), on_screen(pile.global_position))
	check(names(hand) + "/" + names(pile), "ABCDE/", "cards")
	check_idle("after")
	check(table.pick_up(hand.get_card(0)), true, "pick up from code")
	check(table.drop_on(pile), false, "drop from code")
	check_idle("after dropping from code")


func test_changes_during_a_drag() -> void:
	var up := on_screen(pile.global_position)
	await drag(over(hand.get_card(1)), up)
	await settle()
	var card := hand.get_card(1)
	var place := card.global_position
	hand.add_card(new_card("X"), 0)
	pile.add_card(new_card("Y"))
	hand.get_card(1).free()  # A
	await frames(3)
	check(table.is_dragging(), true, "still held")
	check_near(card.global_position, place, 0.01, "not disturbed")
	move_mouse(up + Vector2(40, 0))
	await frames(2)
	check(shown(pile), "Y_", "gap")
	move_mouse(up + Vector2(70, 0))  # over the gap, but outside the pile as it was
	await frames(2)
	check(shown(pile), "Y_", "the gap stays open")
	release(up + Vector2(70, 0))
	check(names(hand) + "/" + names(pile), "XCDE/YB", "dropped")


func test_lost_release_and_focus() -> void:
	await drag(over(hand.get_card(1)), EMPTY)
	_held_buttons = 0
	move_mouse(EMPTY + Vector2(5, 0))
	check_idle("button is up")
	await drag(over(hand.get_card(1)), EMPTY)
	table.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check_idle("focus lost")
	release(EMPTY)


func test_ui_above_the_table() -> void:
	var panel := ColorRect.new()
	var up := on_screen(pile.global_position)
	panel.position = up - Vector2(150, 100)
	panel.size = Vector2(300, 200)
	add_child(panel)
	await frames(1)
	await drag_and_drop(over(hand.get_card(0)), up)
	check(names(pile), "A", "a drag passes under it")
	press(up)
	move_mouse(up + Vector2(0, 60))
	check(table.is_dragging(), false, "a press on it stays with the UI")
	release(up)
	move_mouse(over(hand.get_card(0)))
	await frames(2)
	check(hand.get_card(0)._is_hovered, true, "hovered")
	move_mouse(up)
	await frames(2)
	check(hand.get_card(0)._is_hovered, false, "not hovered from under UI")


func test_hover() -> void:
	var log := []
	for card in hand.get_cards():
		card.hover_changed.connect(func(which, on): log.append(which.name + ("+" if on else "-")))
	for to: Vector2 in [over(hand.get_card(0)), over(hand.get_card(1)), EMPTY]:
		move_mouse(to)
		await frames(2)
	check(log, ["A+", "A-", "B+", "B-"], "one at a time")
	move_mouse(over(hand.get_card(1), Vector3(1, 0, 0)))
	await frames(2)
	hand.get_card(1).free()
	await frames(2)
	check(table._hovered != null, true, "the next card slides under the mouse")


func test_touch() -> void:
	var up := on_screen(pile.global_position)
	var from := over(hand.get_card(0))
	var clicks := [0]
	hand.get_card(0).clicked.connect(func(_card): clicks[0] += 1)
	for pressed: bool in [true, false]:
		touch(from, pressed)
		send_button(from, pressed, true)  # Godot sends a copy as a mouse event
	check(clicks[0], 1, "one tap is one click")

	touch(from, true)
	touch_move(up)
	await frames(1)
	touch_move(EMPTY, 1)
	touch(up, false)
	check(names(pile), "A", "dragged")

	touch(over(hand.get_card(0)), true)
	touch_move(up)
	touch(EMPTY, true, 1)
	check_idle("second finger cancels")
	touch(up, false)
	touch(EMPTY, false, 1)
	check(names(pile), "A", "nothing dropped")


func test_camera_and_subviewport() -> void:
	var holder := SubViewport.new()
	holder.size = Vector2i(1152, 648)
	add_child(holder)
	table.reparent(holder)
	camera.reparent(holder)
	camera.make_current()
	view = holder
	await frames(2)
	await drag_and_drop(over(hand.get_card(0)), on_screen(pile.global_position))
	check(names(pile), "A", "in a SubViewport")

	var above := Camera3D.new()
	holder.add_child(above)
	above.position = Vector3(2, 8, 14)
	above.look_at(Vector3.ZERO)
	above.make_current()
	camera = above
	await drag_and_drop(over(hand.get_card(0)), over(pile.get_card(0), Vector3(1.2, 0, 0)))
	check(names(pile).length(), 2, "with another camera")

	await drag(over(hand.get_card(0)), EMPTY)
	holder.remove_child(camera)
	for child in holder.get_children():
		if child is Camera3D:
			child.free()  # no camera at all
	await frames(2)
	release(EMPTY)
	check_idle("without a camera")
	above.free()


func test_above_the_horizon() -> void:
	hand.rotation.x = -PI / 2
	camera.position = Vector3(0, 3, 12)
	camera.rotation.x = -0.1
	pile.visible = false
	await settle()
	var card := hand.get_card(1)
	await drag(over(card), Vector2(576, 20))
	await settle()
	check(card.global_position.is_finite(), true, "finite")
	check(card.global_position.length() < 200.0, true, "not far away: %s" % card.global_position)
	release(Vector2(576, 20))
	check(names(hand), "ABCDE", "hand")


func test_without_a_mouse() -> void:
	table.highlight(hand.get_card(1))
	await frames(3)
	check(hand.get_card(1)._is_hovered, true, "highlight stays")
	check(table.pick_up(hand.get_card(1)), true, "picked up")
	await frames(2)
	check(table.drop_on(pile), true, "dropped")
	check(names(hand) + "/" + names(pile), "ACDE/B", "moved")
	pile.rules = CardZoneRules.new()
	pile.rules.allow_drop = false
	table.pick_up(hand.get_card(0))
	check(table.drop_on(pile), false, "refused")
	check(names(hand), "ACDE", "back")
	hand.rules = CardZoneRules.new()
	hand.rules.allow_drag = false
	check(table.pick_up(hand.get_card(0)), false, "may not be picked up")
	check_idle("after")


func test_zone_added_before_it_is_in_the_scene() -> void:
	var outside := new_zone("Outside", Vector3.ZERO)
	table.add_zone(outside)
	add_child(outside)
	await frames(1)
	await drag_and_drop(over(hand.get_card(0)), on_screen(Vector3.ZERO))
	check(names(outside), "A", "works")
	outside.queue_free()
	await frames(2)
	check(table._zones.size(), 2, "forgotten once it is freed")

	var never_used := new_zone("Never", Vector3.ZERO)
	table.add_zone(never_used)
	never_used.free()
	check(table._zones.size(), 2, "also if it was never in the scene")
	move_mouse(over(hand.get_card(0)))
	await frames(2)
	check(hand.get_card(0)._is_hovered, true, "hover still works")


func test_zone_on_a_card() -> void:
	var card := hand.get_card(2)
	var slot := new_zone("Slot", Vector3(0, -0.5, 0.05))
	slot.layout = CardPileLayout.new()
	slot.drop_margin = 0.0
	card.add_child(slot)
	slot.add_card(new_card("X"))
	pile.add_card(card)
	await settle()
	await drag_and_drop(over(hand.get_card(0)), over(card, Vector3(0, -0.5, 0)))
	check(names(slot), "XA", "cards can be dropped on it")

	await settle()
	await drag(over(card, Vector3(0, 1.6, 0)), on_screen(hand.global_position))
	await settle()
	check(shown(hand), "B_DE", "over the hand, not over itself")
	release(on_screen(hand.global_position))
	check(names(hand), "BCDE", "dropped")
	check(names(slot), "XA", "with the cards on it")
	table.pick_up(card)
	check(table.drop_on(slot), false, "not on itself, from code either")


func test_hover_ends_when_code_moves_the_card_away() -> void:
	var away := new_zone("Away", Vector3(0, 0, 0))
	add_child(away)
	var log: PackedStringArray = []
	for card in hand.get_cards():
		card.hover_changed.connect(func(c, is_on): log.append("%s %s" % [c.name, is_on]))
	var card := hand.get_card(2)
	move_mouse(over(card))
	await settle()
	away.add_card(card)
	move_mouse(Vector2(5, 5))
	await settle()
	check(log, PackedStringArray(["C true", "C false"]), "to a zone without a table")
	check_near(card.position, Vector3.ZERO, 0.01, "not lifted")
	check_near(card.scale, Vector3.ONE, 0.01, "not enlarged")

	log.clear()
	card = hand.get_card(0)
	table.highlight(card)
	await settle()
	hand.remove_cards([card])
	await frames(2)
	check(log, PackedStringArray(["A true", "A false"]), "out of play")
	away.add_card(card)
	check_near(card.scale, Vector3.ONE, 0.01, "does not shrink as it comes back")


func test_a_hovered_card_may_be_freed() -> void:
	move_mouse(over(hand.get_card(2)))
	await frames(3)
	hand.get_card(2).free()
	table.highlight(hand.get_card(0))
	await frames(2)
	check(hand.get_card(0)._is_hovered, true, "highlight goes on to the next")
	hand.get_card(0).queue_free()
	await frames(3)
	move_mouse(over(hand.get_card(1)))
	await frames(2)
	check(hand.get_card(1)._is_hovered, true, "and the mouse too")


func test_grip_between_zones_of_different_scale() -> void:
	hand.scale = Vector3.ONE * 0.4
	hand.rules = RunRules.new()
	pile.add_cards([new_card("X"), new_card("Y")])
	pile.scale = Vector3.ONE * 1.5
	await settle()
	var grip := Vector3(1.0, 1.4, 0)
	var to := on_screen(pile.global_position)
	var card := hand.get_card(3)
	await drag(over(card, grip), to)
	await settle()
	await settle()
	var hit: Vector3 = CardTable3D._hit(table._get_ray(to), card.global_transform)
	var pointed := card.global_transform.affine_inverse() * hit
	check_near(pointed, grip, 0.02, "the pointer stays on the same spot of the card")
	var apart := hand.get_card(4).global_position - card.global_position
	check_near(apart, Vector3(1.2, 0, 0.004), 0.01, "held cards keep their distance")
	release(to)


func test_rules_that_change_during_a_drag() -> void:
	var log: Array[bool] = []
	pile.rules = CardZoneRules.new()
	table.drag_target_changed.connect(func(_zone, is_allowed, _card): log.append(is_allowed))
	await drag(over(hand.get_card(0)), on_screen(pile.global_position))
	check(shown(pile), "_", "a gap")
	pile.rules.allow_drop = false
	await frames(2)
	check(shown(pile), "", "no gap")
	check(log.back(), false, "told that it is not allowed")
	pile.rules.allow_drop = true
	await frames(2)
	check(shown(pile), "_", "a gap again")
	check(log.back(), true, "told that it is allowed")
	release(on_screen(pile.global_position))
	check(names(pile), "A", "dropped")


func test_picking_up_the_next_card_in_a_handler() -> void:
	var log: PackedStringArray = []
	var next := hand.get_card(1)
	table.drag_started.connect(func(cards): log.append("started " + names_of(cards)))
	table.drag_ended.connect(func(cards): log.append("ended " + names_of(cards)))
	table.cards_moved.connect(func(_move): table.pick_up(next), CONNECT_ONE_SHOT)
	table.pick_up(hand.get_card(0))
	table.drop_on(pile)
	check(log, PackedStringArray(["started A", "ended A", "started B"]), "in order")
	check(table.is_dragging(), true, "the second drag goes on")
	table.drop_on(pile)
	check(names(pile), "AB", "pile")
	check(log.size(), 4, "each drag ends once")


func _all_layouts() -> Array[CardZoneLayout]:
	return [CardRowLayout.new(), CardFanLayout.new(), CardCascadeLayout.new()]


func _sorted() -> Array[CardNode3D]:
	var cards := hand.get_cards()
	cards.sort_custom(func(a, b): return String(a.name) < String(b.name))
	return cards


class RunRules:
	extends CardZoneRules

	func get_dragged_cards(card: CardNode3D, zone: CardZone3D) -> Array[CardNode3D]:
		return zone.get_cards().slice(zone.get_card_index(card))


func test_without_insert_drops_go_on_the_end() -> void:
	pile.rules = CardZoneRules.new()
	pile.rules.drop_mode = CardZoneRules.DropMode.END
	pile.add_cards([new_card("X"), new_card("Y")])
	await frames(2)
	await drag(over(hand.get_card(0)), over(pile.get_card(0), Vector3(-1, 0, 0)))
	check(shown(pile), "XY_", "the gap is at the end")
	release(over(pile.get_card(0), Vector3(-1, 0, 0)))
	check(names(pile), "XYA", "dropped at the end")

	hand.rules = pile.rules
	table.pick_up(hand.get_card(0))
	check(table.drop_on(hand, 1), true, "from code too")
	check(names(hand), "CDEB", "moved to the end")
