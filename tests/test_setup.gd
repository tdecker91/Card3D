extends "res://tests/test_case.gd"
## Setting a table up in the editor: cards placed in the scene, warnings, and the preview.


func test_cards_placed_in_the_scene_join_their_zone() -> void:
	var zone := new_zone("Placed", Vector3(0, 0, 0))
	for card_name in ["X", "Y"]:
		var card := new_card(card_name)
		card.position = Vector3(3, 3, 3)
		zone.add_child(card)
	zone.add_child(Node3D.new())  # not a card, so it is left alone
	table.add_child(zone)

	check(names(zone), "XY", "cards in the zone")
	check_near(zone.get_card(0).position, zone._slots[0].origin, 0.001, "starts in its place")
	check(zone.get_child_count(), 3, "nothing was removed")


func test_a_card_outside_a_zone_stays_where_it_is() -> void:
	var card := new_card("X")
	card.position = Vector3(5, 1, 2)
	add_child(card)
	await frames(3)
	check_near(card.position, Vector3(5, 1, 2), 0.001, "position")


func test_an_empty_zone_expects_cards_of_its_card_size() -> void:
	pile.card_size = Vector2(1, 2)
	pile.drop_margin = 0.0
	check(pile._get_drop_rect().size, Vector2(1, 2), "drop area")


func test_zone_warnings() -> void:
	hand.layout = CardRowLayout.new()
	check(_warnings(hand), "", "a good zone")

	hand.layout = null
	check_contains(_warnings(hand), "no layout")
	hand.layout = UntooledLayout.new()
	check_contains(_warnings(hand), "@tool")
	hand.layout = CardFanLayout.new()

	hand.card_size = Vector2(0, 3)
	check_contains(_warnings(hand), "Card Size")
	hand.card_size = Vector2(2, 3)

	hand.drop_size = Vector2(4, 0)
	check_contains(_warnings(hand), "Drop Size")
	hand.drop_size = Vector2.ZERO

	hand.scale = Vector3(2, 2, 2)
	check(_warnings(hand), "", "evenly scaled")
	table.scale = Vector3(1, 3, 1)
	check_contains(_warnings(hand), "stretched")
	table.scale = Vector3.ONE

	var lonely := new_zone("Lonely", Vector3.ZERO)
	lonely.layout = CardRowLayout.new()
	add_child(lonely)
	check_contains(_warnings(lonely), "not below a CardTable3D")


func test_table_and_card_warnings() -> void:
	check(_warnings(table), "", "a table with zones")
	var empty := CardTable3D.new()
	add_child(empty)
	check_contains(_warnings(empty), "no zones")
	var group := Node3D.new()
	group.add_child(new_zone("Nested", Vector3.ZERO))
	empty.add_child(group)
	check(_warnings(empty), "", "a zone further down")

	var card := new_card("X")
	add_child(card)
	check(_warnings(card), "", "a good card")
	card.size = Vector2.ZERO
	check_contains(_warnings(card), "Size")
	card.size = Vector2.ONE
	card.scale = Vector3(2, 2, 2)
	check_contains(_warnings(card), "scale")


func test_preview_outlines_match_the_layout() -> void:
	var zone := new_zone("Preview", Vector3.ZERO)
	zone.layout = CardRowLayout.new()
	zone.preview_count = 3
	table.add_child(zone)
	zone._get_editor().draw_outlines()

	# Three cards 2.5 wide with gaps of 0.5, and a drop margin of 0.5 all round
	var bounds := zone._get_editor().outlines.get_aabb()
	check_near(bounds.size, Vector3(9.5, 4.5, 0.02), 0.001, "size of the drawing")
	check(zone.get_child_count(), 0, "not among the zone's own children")
	zone.preview_count = 0
	zone._get_editor().draw_outlines()
	check_near(zone._get_editor().outlines.get_aabb().size, Vector3(3.5, 4.5, 0), 0.001, "no cards")


## Everything a game can use needs a comment, because Godot shows it as help.
func test_everything_public_has_help() -> void:
	var declaration := RegEx.create_from_string(
		"^(?:signal|(?:@export\\S*(?:\\([^)]*\\))? )?var|(?:@abstract )?func) ([a-z]\\w*)"
	)
	var count := 0
	for folder in ["res://addons/card_3d", "res://addons/card_3d/layouts"]:
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".gd"):
				continue
			var lines := FileAccess.get_file_as_string(folder.path_join(file)).split("\n")
			for i in lines.size():
				var found := declaration.search(lines[i])
				if not found:
					continue
				count += 1
				var is_override := found.get_string(1) in ["get_slots", "get_drop_index"]
				if not lines[i - 1].begins_with("##") and not is_override:
					failures.append("%s: %s has no help" % [file, found.get_string(1)])
	if count < 50:
		failures.append("only %d members found, so the search is broken" % count)


func check_contains(text: String, part: String) -> void:
	if not text.contains(part):
		failures.append('expected a warning with "%s", got "%s"' % [part, text])


func _warnings(node: Node) -> String:
	return "\n".join(node._get_configuration_warnings())


class UntooledLayout:
	extends CardZoneLayout

	func get_slots(cards: Array[CardNode3D]) -> Array[Transform3D]:
		var slots: Array[Transform3D] = []
		slots.resize(cards.size())
		return slots
