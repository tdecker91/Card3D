extends Node
## Base for the headless tests: builds a small table and sends real mouse and touch events to it.
##
## Every method whose name starts with "test_" runs on a fresh table. See run_tests.gd.

const CARD_NAMES := "ABCDEFGHIJ"
## Off the card's centre, but well inside it.
const GRIP := Vector3(0.1, 0.2, 0.0)

var failures: PackedStringArray = []
var view: Viewport  # receives the events
var camera: Camera3D
var table: CardTable3D
var hand: CardZone3D
var pile: CardZone3D

var _held_buttons: int = 0


func check(actual: Variant, expected: Variant, what: String) -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [what, expected, actual])


func check_near(actual: Vector3, expected: Vector3, tolerance: float, what: String) -> void:
	if actual.distance_to(expected) > tolerance:
		failures.append("%s: expected about %s, got %s" % [what, expected, actual])


## Five cards A to E in a row along the bottom, and an empty row above them.
func set_up() -> void:
	_held_buttons = 0
	view = get_viewport()
	camera = Camera3D.new()
	camera.position = Vector3(0, 0, 16)
	add_child(camera)
	camera.make_current()
	table = CardTable3D.new()
	hand = new_zone("Hand", Vector3(0, -3, 0))
	pile = new_zone("Pile", Vector3(0, 4, 0))
	table.add_child(hand)
	table.add_child(pile)
	add_child(table)
	for i in 5:
		hand.add_card(new_card(CARD_NAMES[i]))
	await frames(2)


func tear_down() -> void:
	for child in get_children():
		child.queue_free()
	await frames(2)


func new_zone(zone_name: String, at: Vector3) -> CardZone3D:
	var zone := CardZone3D.new()
	zone.name = zone_name
	zone.position = at
	return zone


func new_card(card_name: String) -> CardNode3D:
	var card := CardNode3D.new()
	card.name = card_name
	return card


func names(zone: CardZone3D) -> String:
	return names_of(zone.get_cards())


func names_of(cards: Array) -> String:
	var result := ""
	for card in cards:
		result += String(card.name).left(1) if is_instance_valid(card) else "?"
	return result


## Order the zone is showing, which differs from its cards during a drag. "_" is a gap.
func shown(zone: CardZone3D) -> String:
	if not zone._is_previewing:
		return names(zone)
	var result := ""
	for card in zone._shown:
		result += "_" if table._held.has(card) else String(card.name)
	return result


func frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Long enough for cards to arrive.
func settle() -> void:
	await get_tree().create_timer(0.6).timeout


func on_screen(world_position: Vector3) -> Vector2:
	return camera.unproject_position(world_position)


## Where a card rests on the screen, whatever it is doing now.
func over(card: CardNode3D, offset: Vector3 = GRIP) -> Vector2:
	var slot := card.zone._slots[card.zone.get_card_index(card)]
	return on_screen(card.zone.global_transform * slot * offset)


func move_mouse(to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.button_mask = _held_buttons
	view.push_input(event)


func press(at: Vector2) -> void:
	send_button(at, true)


func release(at: Vector2) -> void:
	send_button(at, false)


func click(at: Vector2) -> void:
	move_mouse(at)
	press(at)
	release(at)


## Picks a card up and leaves it held at the given point.
func drag(from: Vector2, to: Vector2) -> void:
	move_mouse(from)
	press(from)
	move_mouse(from + Vector2(0, -20))
	move_mouse(to)
	await frames(2)


func drag_and_drop(from: Vector2, to: Vector2) -> void:
	await drag(from, to)
	release(to)


func touch(at: Vector2, pressed: bool, finger: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = pressed
	event.index = finger
	view.push_input(event)


func touch_move(to: Vector2, finger: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.position = to
	event.index = finger
	view.push_input(event)


## Emulated events are the copies Godot makes of touches.
func send_button(at: Vector2, pressed: bool, emulated: bool = false) -> void:
	_held_buttons = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = _held_buttons
	event.pressed = pressed
	if emulated:
		event.device = InputEvent.DEVICE_ID_EMULATION
	view.push_input(event)
