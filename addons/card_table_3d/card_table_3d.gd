@tool
@icon("res://addons/card_table_3d/icons/card_table_3d.svg")
class_name CardTable3D
extends Node3D
## Lets the player hover, click and drag the cards in the [CardZone3D]s below it.
##
## Zones anywhere under the table register themselves. What may be moved is decided by each zone's
## [member CardZone3D.rules].
## [br][br]
## Nothing changes until a drag is dropped: held cards stay in their zone, and the gap is a preview.
## Signals are emitted when the drag is completely over, so handlers may free or move the cards.
## [br][br]
## A drop is a request, which is granted at once unless the game wants to ask a server first: see
## [signal move_requested].
## [br][br]
## If you extend this and write your own [code]_input[/code] or [code]_unhandled_input[/code], call
## [code]super(event)[/code] in it, or the table cannot see the pointer.

## The player picked cards up.
signal drag_started(cards: Array[CardNode3D])
## The cards are no longer held, whether they were dropped, refused or cancelled. Comes after
## [signal cards_moved] and [signal drop_rejected].
signal drag_ended(cards: Array[CardNode3D])
## The held cards are over another zone now, or over none, which is null. Also emitted for the zone
## they come from, and with null when the drag ends. [param is_allowed] tells if the rules would let
## them drop there.
signal drag_target_changed(zone: CardZone3D, is_allowed: bool)
## The player moved cards to another zone, or to another place in the same one.
signal cards_moved(move: CardMove)
## The player dropped cards on another zone, and the rules or [method reject_move] said no. The
## cards are on their way back.
signal drop_rejected(move: CardMove)
## The player dropped cards where the rules allow it, and the move is about to be made. To let a
## server decide, call [method postpone_move] here. The cards then stay where they were dropped, and
## the zones do not change until you answer with [method confirm_move] or [method reject_move].
signal move_requested(move: CardMove)

enum State { IDLE, PRESSED, DRAGGING }

## For [method confirm_move]: the place where the cards are shown.
const AS_SHOWN := -2
const _MOUSE := -1
const _NO_POINTER := -2  # picked up from code

## The camera the player looks through. If empty, the viewport's current camera.
@export var camera: Camera3D
## How far the pointer moves, in pixels, before a press becomes a drag.
@export_range(0.0, 50.0, 1.0, "suffix:px") var drag_threshold := 10.0
## How far held cards float above the zone.
@export var drag_height := 1.0

@export_group("Tilt")
## How much held cards lean into the movement, in degrees for each unit per second.
@export var tilt := 1.2
## Held cards never lean further than this.
@export_range(0.0, 80.0, 1.0, "suffix:°") var max_tilt := 35.0

var _zones: Array[CardZone3D] = []
var _waiting: Array[CardMove] = []  # requested but not made yet, oldest first

var _state := State.IDLE
var _pointer := _MOUSE  # or the index of a finger
var _pointer_position := Vector2.ZERO
var _press_position := Vector2.ZERO

var _hovered: CardNode3D
var _can_hover := false  # the mouse is over the table, not over UI or outside the window
var _saw_unhandled_motion := true
var _is_highlighted := false  # by highlight(), not by the mouse

var _pressed_card: CardNode3D
var _source: CardZone3D  # the zone that was pressed, and where held cards come from
var _grab_offset := Vector3.ZERO  # from the card's centre to the pointer, in zone units

var _held: Array[CardNode3D] = []
var _held_poses: Array[Transform3D] = []  # relative to the pressed card
var _last_hold := Vector3.ZERO
var _let_go: Array[CardNode3D] = []  # dropped, but drag_ended still has to report it

var _target: CardZone3D  # the zone under the cursor
var _target_index := -1
var _is_target_allowed := false
var _must_ask_again := false
var _reported_target := 0  # the last one in drag_target_changed, by id, as it may be freed
var _is_reported_allowed := false


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_EXIT_TREE, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			cancel_drag()
			_can_hover = false
		NOTIFICATION_WM_MOUSE_EXIT:
			_can_hover = false
		NOTIFICATION_READY:
			var is_game := not Engine.is_editor_hint()
			set_process_internal(is_game)
			set_process_input(is_game)
			set_process_unhandled_input(is_game)
		NOTIFICATION_INTERNAL_PROCESS:
			_advance(get_process_delta_time())


func _get_configuration_warnings() -> PackedStringArray:
	if _has_zone_below(self):
		return []
	return [
		(
			"This table has no zones, so there is nothing to play with."
			+ " Add a CardZone3D anywhere below it, or call add_zone() from code."
		)
	]


func _has_zone_below(node: Node) -> bool:
	return node.get_children().any(
		func(child): return child is CardZone3D or _has_zone_below(child)
	)


## Follows the pointer while a button is down. UI above the table cannot interrupt a drag here.
func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return  # a copy of a touch as a mouse event, or the other way round

	if _state == State.IDLE:
		if event is InputEventMouseMotion:
			# If this is still false next frame, UI took the event
			_saw_unhandled_motion = false
		return
	if _pointer == _NO_POINTER:
		return

	if event is InputEventMouseMotion and _pointer == _MOUSE:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			cancel_drag()  # released where we could not see it
			return
		_move_pointer(event.position)
	elif event is InputEventScreenDrag and event.index == _pointer:
		_move_pointer(event.position)
	elif event is InputEventMouseButton and _pointer == _MOUSE:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_release_pointer(event.position)
	elif event is InputEventScreenTouch:
		if event.index != _pointer:
			if event.pressed:
				cancel_drag()  # a second finger, such as a pinch
		elif event.canceled:
			cancel_drag()
		elif not event.pressed:
			_release_pointer(event.position)


## Presses and hover only count when no UI wanted them.
func _unhandled_input(event: InputEvent) -> void:
	if _state != State.IDLE or event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	if event is InputEventMouseMotion:
		_pointer_position = event.position
		_can_hover = true
		_is_highlighted = false
		_saw_unhandled_motion = true
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_press_pointer(event.position, _MOUSE)
	elif event is InputEventScreenTouch and event.pressed:
		_can_hover = false
		_press_pointer(event.position, event.index)


func _advance(delta: float) -> void:
	_follow_moving_zones()
	if _state == State.DRAGGING:
		_update_target()
		if _state == State.DRAGGING:  # the game may have ended the drag
			_hold_cards(delta)
	elif _state == State.IDLE:
		if _hovered and not _zones.has(_hovered._zone):
			_set_hovered(null)  # code took it away
		if not _saw_unhandled_motion:
			_saw_unhandled_motion = true
			_can_hover = false
			_set_hovered(null)
		elif _can_hover:
			_set_hovered(_find_card(_pointer_position).get("card"))
		elif _hovered and not _is_highlighted:
			_set_hovered(null)


## Adds a zone that is somewhere else in the scene. Zones under the table are added automatically.
func add_zone(zone: CardZone3D) -> void:
	if _zones.has(zone):
		return
	if is_instance_valid(zone._table) and zone._table != self:
		zone._table.remove_zone(zone)
	zone._table = self
	_zones.append(zone)


## Stops the player from using a zone. A drag from it is cancelled.
func remove_zone(zone: CardZone3D) -> void:
	if not _zones.has(zone):
		return
	_zones.erase(zone)
	_forget_broken_moves()
	zone._table = null
	if zone.is_inside_tree() and not zone.is_queued_for_deletion():
		zone._refresh()
	if _hovered and _hovered._zone == zone:
		_set_hovered(null)
	if _source == zone:
		cancel_drag()
	elif _target == zone:
		zone._end_preview()
		_target = null
		_must_ask_again = true


## Returns true while the player holds cards.
func is_dragging() -> bool:
	return _state == State.DRAGGING


## Puts held cards back where they were. Does nothing if there is no drag.
func cancel_drag() -> void:
	var cards := _end_gesture()
	if not cards.is_empty():
		_let_go = cards
		_report_drag_ended()


## Shows a card as hovered, for playing without a mouse. Null shows none. Moving the mouse takes
## over again.
func highlight(card: CardNode3D) -> void:
	_can_hover = false
	_is_highlighted = card != null
	_set_hovered(card)


## Starts holding a card as if the player had dragged it, for playing without a mouse. Follow it
## with [method drop_on] or [method cancel_drag]. Returns false if the rules do not allow it.
func pick_up(card: CardNode3D) -> bool:
	if not is_instance_valid(card) or not _zones.has(card._zone):
		push_error("CardTable3D: pick_up needs a card that is in one of the table's zones.")
		return false
	cancel_drag()
	_report_drag_ended()  # a handler of the last drop may be asking
	_pointer = _NO_POINTER
	_source = card._zone
	_pressed_card = card
	_grab_offset = Vector3.ZERO
	if _start_drag():
		return true
	_end_gesture()
	return false


## Drops the held cards on a zone, following the rules. [param index] works as in
## [method CardZone3D.add_cards]. Returns false if the drop is refused, and the cards go back.
func drop_on(zone: CardZone3D, index: int = -1) -> bool:
	if _state != State.DRAGGING or not _zones.has(zone):
		push_error("CardTable3D: drop_on needs held cards, and one of the table's zones.")
		return false
	if _is_on_held_card(zone):
		push_error("CardTable3D: %s is on a held card, so it cannot be dropped there." % zone.name)
		return false
	var room := _without_held(zone).size()
	if index < -1 or index > room:
		push_error(
			(
				"CardTable3D: index %d is out of range in %s, which has room for 0 to %d."
				% [index, zone.name, room]
			)
		)
		return false
	_set_target(zone, room if index == -1 else index)
	return _drop()


## Makes a move wait for an answer. Call it in a handler of [signal move_requested]. Until the
## answer its cards cannot be picked up, and the player can go on with the others.
func postpone_move(move: CardMove) -> void:
	move._is_postponed = true


## Makes a move that waits for an answer, and puts the cards where they are shown.
## Pass an [param index] as in [method CardZone3D.add_cards] if the server decided on another place.
## [br][br]
## Returns false if the move is no longer possible, because the cards or zones are gone, or code
## moved the cards. An [param index] that does not exist is an error, and sends the cards home as
## [method reject_move] does.
func confirm_move(move: CardMove, index: int = AS_SHOWN) -> bool:
	_forget_broken_moves()
	if not _waiting.has(move):
		return false
	var place := _to_real_index(move.to_zone, move.to_zone._view, move.cards)
	if index == AS_SHOWN:
		_keep_in_front(move)
	else:
		place = index
	_stop_waiting(move)
	_count_from_indices(move)
	if not move.to_zone._place(move.cards, place, 0.0, true):
		_send_home(move)
		return false
	move.to_index = place
	cards_moved.emit(move)
	return true


## Refuses a move that waits for an answer, and sends the cards back home.
func reject_move(move: CardMove) -> void:
	_forget_broken_moves()
	if not _waiting.has(move):
		return
	_stop_waiting(move)
	_send_home(move)


func _send_home(move: CardMove) -> void:
	move.from_zone._refresh()
	if move.to_zone != move.from_zone:
		move.to_zone._refresh()
		drop_rejected.emit(move)


func _press_pointer(at: Vector2, pointer: int) -> void:
	var hit := _find_card(at)
	if hit and not hit.card:
		return  # a waiting card
	var zone: CardZone3D = hit.card._zone if hit else _find_zone(at)
	if not zone:
		return

	get_viewport().set_input_as_handled()
	_state = State.PRESSED
	_pointer = pointer
	_pointer_position = at
	_press_position = at
	_source = zone
	_pressed_card = hit.get("card")
	_grab_offset = hit.get("offset", Vector3.ZERO)


func _move_pointer(to: Vector2) -> void:
	_pointer_position = to
	if _state == State.PRESSED and to.distance_to(_press_position) > drag_threshold:
		if not _pressed_card or not _start_drag():
			_end_gesture()
	if _state == State.DRAGGING:
		get_viewport().set_input_as_handled()


func _release_pointer(at: Vector2) -> void:
	_move_pointer(at)
	if _state == State.DRAGGING:
		_update_target()
		_drop()
	elif _state == State.PRESSED:
		var card := _pressed_card
		var zone := _source
		_end_gesture()
		if card:
			card.clicked.emit(card)
		if is_instance_valid(zone):
			zone.clicked.emit(zone)


func _start_drag() -> bool:
	var cards := _source._get_rules().get_dragged_cards(_pressed_card, _source)
	if cards.is_empty() or _is_waiting(_pressed_card) or cards.any(_is_waiting):
		return false
	for card in cards:
		if not is_instance_valid(card) or card._zone != _source:
			push_error(
				(
					"CardTable3D: the rules of %s returned a card to drag that is not in it."
					% _source.name
				)
			)
			return false

	_set_hovered(null)
	_state = State.DRAGGING
	_held = cards.duplicate()
	var grabbed := _source._slots[_source._view.find(_pressed_card)]
	for card in _held:
		_held_poses.append(grabbed.affine_inverse() * _source._slots[_source._view.find(card)])
		card._set_held(true)
	_last_hold = _source.global_transform * grabbed.origin

	drag_started.emit(_held.duplicate())
	return _state == State.DRAGGING  # the handler may have cancelled


func _drop() -> bool:
	var zone := _target
	var index := _target_index
	var source := _source
	if not zone:
		cancel_drag()
		return false

	var move := _describe_move(zone, index)
	var is_allowed := _is_allowed(move)
	var is_change := _with_held(zone, index) != zone._view
	var cards := _end_gesture()
	_let_go = cards
	# Rules are the game's code, so check that they left the cards alone
	if cards != move.cards or not is_instance_valid(zone):
		is_allowed = false

	if is_allowed and is_change:
		_start_waiting(move)
		move_requested.emit(move)
		if _waiting.has(move) and not move._is_postponed:
			is_allowed = confirm_move(move)
	elif not is_allowed and zone != source:
		drop_rejected.emit(move)
	_report_drag_ended()
	return is_allowed


func _report_drag_ended() -> void:
	if _let_go.is_empty():
		return
	var cards: Array[CardNode3D] = _let_go.filter(is_instance_valid)
	_let_go = []
	_report_target()
	drag_ended.emit(cards)


## Shows a move as if it were made. Every drop starts here, and most are confirmed at once.
func _start_waiting(move: CardMove) -> void:
	move._cards_before = move.to_zone._view.filter(func(card): return not move.cards.has(card))
	move._cards_before.resize(move.to_index)
	move._between_zones = (
		move.from_zone.global_transform.affine_inverse() * move.to_zone.global_transform
	)
	_waiting.append(move)
	move.from_zone._refresh()
	if move.to_zone != move.from_zone:
		move.to_zone._refresh()


## A waiting card is still in its old zone, but must not go along when that zone moves.
func _follow_moving_zones() -> void:
	for move in _waiting:
		var zones: Array = [move.from_zone, move.to_zone]
		if not zones.all(func(zone): return is_instance_valid(zone) and zone.is_inside_tree()):
			continue
		var between := move.from_zone.global_transform.affine_inverse()
		between *= move.to_zone.global_transform
		if between.is_equal_approx(move._between_zones):
			continue
		var change := between * move._between_zones.affine_inverse()
		move._between_zones = between
		for card in move.cards:
			if is_instance_valid(card):
				card._correct_for_zone_move(change)


func _stop_waiting(move: CardMove) -> void:
	_follow_moving_zones()
	_waiting.erase(move)
	_must_ask_again = true


## Cards that wait behind the cards of [param move] stay behind them once the move is made.
func _keep_in_front(move: CardMove) -> void:
	var view := move.to_zone._view
	for other in _waiting:
		if other.to_zone == move.to_zone and view.find(other.cards[0]) > view.find(move.cards[0]):
			other._cards_before.append_array(move.cards)


func _is_waiting(card: CardNode3D) -> bool:
	return _waiting.any(func(move): return move.cards.has(card))


## Forgets the press or drag, and lets go of the cards. Returns the cards that were held.
func _end_gesture() -> Array[CardNode3D]:
	var cards: Array[CardNode3D] = _held.filter(is_instance_valid)
	_state = State.IDLE
	_pointer = _MOUSE
	_held = []
	_held_poses = []
	_pressed_card = null
	for card in cards:
		card._set_held(false)
	for zone: Variant in [_source, _target]:
		if is_instance_valid(zone):
			zone._end_preview()
	_source = null
	_target = null
	_target_index = -1
	return cards


## Ends waiting moves that cannot be made any more, and sends what is left of their cards home.
func _forget_broken_moves() -> void:
	for move: CardMove in _waiting.duplicate():
		var are_zones_here := _zones.has(move.from_zone) and _zones.has(move.to_zone)
		var are_cards_here := move.cards.all(
			func(card):
				return (
					is_instance_valid(card)
					and not card.is_queued_for_deletion()
					and card._zone == move.from_zone
				)
		)
		if are_zones_here and are_cards_here:
			continue
		_stop_waiting(move)
		for zone: Variant in [move.from_zone, move.to_zone]:
			if is_instance_valid(zone) and _zones.has(zone):
				zone._refresh()


## The cards of a zone, as if all waiting moves were made. This is what the player sees and uses.
func _get_view(zone: CardZone3D) -> Array[CardNode3D]:
	var view: Array[CardNode3D] = zone._cards.filter(func(card): return not _is_waiting(card))
	for move in _waiting:
		if move.to_zone != zone:
			continue
		# Right after the cards it was dropped behind, whatever else has changed since
		var at := view.size()
		while at > 0 and not move._cards_before.has(view[at - 1]):
			at -= 1
		for i in move.cards.size():
			view.insert(at + i, move.cards[i])
	return view


## Where the moving cards in [param view] go among the cards that are really in the zone.
func _to_real_index(zone: CardZone3D, view: Array[CardNode3D], moving: Array[CardNode3D]) -> int:
	var others := zone._cards.filter(func(card): return not moving.has(card))
	for i in range(view.find(moving[0]) - 1, -1, -1):
		if not _is_waiting(view[i]):
			return others.find(view[i]) + 1
	return 0


func _count_from_indices(move: CardMove) -> void:
	move.from_indices.clear()
	for card in move.cards:
		move.from_indices.append(move.from_zone._cards.find(card))


## Called by zones whenever their cards change.
func _on_zone_changed() -> void:
	if _state == State.IDLE:
		return
	if _pressed_card and (not is_instance_valid(_pressed_card) or _pressed_card._zone != _source):
		cancel_drag()
		return
	for card in _held:
		if not is_instance_valid(card) or card._zone != _source:
			cancel_drag()
			return
	_must_ask_again = true


func _set_hovered(card: CardNode3D) -> void:
	if card == _hovered:
		return
	var old: Variant = _hovered  # may be freed
	_hovered = card
	if is_instance_valid(old):
		old._set_hovered(false)
	if card and card == _hovered:  # the handler may have changed it
		card._set_hovered(true)


## Works out which zone and place the held cards are over, and shows it.
func _update_target() -> void:
	if _pointer == _NO_POINTER:
		return
	var zone := _find_zone(_pointer_position)
	_set_target(zone, _find_drop_index(zone) if zone else -1)


func _set_target(zone: CardZone3D, index: int) -> void:
	if zone and not zone._get_rules().allow_insert:
		index = _without_held(zone).size()
	var is_same_place := zone == _target and index == _target_index and not _must_ask_again
	var was_allowed := _is_target_allowed
	_must_ask_again = false
	if zone != _target:
		if _target and _target != _source:
			_target._end_preview()
		for card in _held:
			card._ease_into_hold()  # the new zone may have another height or angle
	_target = zone
	_target_index = index
	_is_target_allowed = zone != null and _is_allowed(_describe_move(zone, index))
	if _state != State.DRAGGING:
		return  # the rules changed something that ended the drag
	if is_same_place and _is_target_allowed == was_allowed:
		return

	if _is_target_allowed:
		zone._preview(_with_held(zone, index))
		if zone != _source:
			_source._preview(_without_held(_source))
	else:
		_source._end_preview()
		if zone:
			zone._end_preview()
	_report_target()


func _report_target() -> void:
	var id := _target.get_instance_id() if _target else 0
	var is_allowed := _target != null and _is_target_allowed
	if id == _reported_target and is_allowed == _is_reported_allowed:
		return
	_reported_target = id
	_is_reported_allowed = is_allowed
	drag_target_changed.emit(_target, is_allowed)


func _is_allowed(move: CardMove) -> bool:
	if move.from_zone != move.to_zone and not move.from_zone._get_rules().can_release(move):
		return false
	return move.to_zone._get_rules().can_accept(move)


func _describe_move(zone: CardZone3D, index: int) -> CardMove:
	var move := CardMove.new()
	move.cards = _held.duplicate()
	move.from_zone = _source
	for card in _held:
		move.from_indices.append(_source._view.find(card))
	move.to_zone = zone
	move.to_index = index
	move.by_player = true
	return move


func _without_held(zone: CardZone3D) -> Array[CardNode3D]:
	return zone._view.filter(func(card): return not _held.has(card))


func _with_held(zone: CardZone3D, index: int) -> Array[CardNode3D]:
	var order := _without_held(zone)
	for i in _held.size():
		order.insert(index + i, _held[i])
	return order


func _find_drop_index(zone: CardZone3D) -> int:
	var hit: Variant = _hit(_get_ray(_pointer_position), zone.global_transform)
	if hit == null:
		return _without_held(zone).size()

	# Lay the zone out with the cards in it. They can go in any place but the last few, which are
	# taken by the rest of the held cards.
	var room := _without_held(zone).size()
	var slots := zone._get_slots_for(_with_held(zone, room)).slice(0, room + 1)
	# Held cards keep the size they have in their own zone
	var to_zone := zone.global_transform.affine_inverse().basis * _get_held_basis(zone)
	var point: Vector3 = hit + to_zone * (_held_poses[0].origin - _grab_offset)
	return clampi(zone._get_layout().get_drop_index(point, slots), 0, room)


## Moves the held cards to the pointer.
func _hold_cards(delta: float) -> void:
	var plane := _get_hold_plane()
	var held_basis := _get_held_basis(_target if _target else _source)
	var goal := _last_hold
	if _pointer == _NO_POINTER:
		goal = plane * _source._slots[_source._view.find(_pressed_card)].origin
	else:
		var ray := _get_ray(_pointer_position)
		var depth: Variant = _hit_distance(ray, plane) if ray else null
		if depth != null:  # otherwise the pointer is above the horizon
			goal = ray.origin + ray.direction * depth - held_basis * _grab_offset

	var velocity := (goal - _last_hold) / delta if delta > 0.0 else Vector3.ZERO
	_last_hold = goal

	var rotation_goal := plane.basis.get_rotation_quaternion()
	var speed := plane.basis.inverse() * velocity
	var lean := (Vector2(-speed.y, speed.x) * deg_to_rad(tilt)).limit_length(deg_to_rad(max_tilt))
	var pose := Transform3D(held_basis, goal)
	for i in _held.size():
		var rotation_offset := _held_poses[i].basis.get_rotation_quaternion()
		_held[i]._hold_at(
			pose * _held_poses[i].origin, rotation_goal * rotation_offset, lean, delta
		)


func _get_hold_plane() -> Transform3D:
	var below := _target if _target else _source
	return below.global_transform.translated_local(Vector3(0.0, 0.0, drag_height))


## Turned as the zone below, but with the scale of the zone that the held cards are still in.
func _get_held_basis(below: CardZone3D) -> Basis:
	var turn := below.global_basis.get_rotation_quaternion()
	return Basis(turn).scaled_local(_source.global_basis.get_scale())


## Returns the card nearest to the camera as "card", and where it was hit as "offset". Empty if
## there is none, and with a null card for one that is waiting. Cards are tested where they rest, so
## one that lifts on hover does not slip away.
func _find_card(at: Vector2) -> Dictionary:
	var ray := _get_ray(at)
	var result := {}
	var nearest := INF
	for zone in _zones:
		if ray.is_empty() or not zone.is_visible_in_tree():
			continue
		for i in zone._view.size():
			var card := zone._view[i]
			var pose := zone.global_transform * zone._slots[i]
			var distance: Variant = _hit_distance(ray, pose)
			if distance == null or distance >= nearest or not card.visible:
				continue
			var point: Vector3 = pose.affine_inverse() * (ray.origin + ray.direction * distance)
			if absf(point.x) <= card.size.x / 2.0 and absf(point.y) <= card.size.y / 2.0:
				nearest = distance
				result = {"card": null if _is_waiting(card) else card, "offset": point}
	return result


## Returns the zone whose drop area is under the pointer, or null.
func _find_zone(at: Vector2) -> CardZone3D:
	var ray := _get_ray(at)
	var result: CardZone3D = null
	var nearest := INF
	for zone in _zones:
		if ray.is_empty() or not zone.is_visible_in_tree() or _is_on_held_card(zone):
			continue
		var distance: Variant = _hit_distance(ray, zone.global_transform)
		if distance == null or distance >= nearest:
			continue
		var point: Vector3 = _hit(ray, zone.global_transform)
		if zone._get_drop_rect().has_point(Vector2(point.x, point.y)):
			nearest = distance
			result = zone
	return result


func _is_on_held_card(zone: CardZone3D) -> bool:
	return _held.any(func(card): return card.is_ancestor_of(zone))


## Returns the "origin" and "direction" of the pointer in the world. Empty if there is no camera.
func _get_ray(at: Vector2) -> Dictionary:
	var eye := camera if is_instance_valid(camera) else get_viewport().get_camera_3d()
	if not eye or not eye.is_inside_tree():
		return {}
	return {"origin": eye.project_ray_origin(at), "direction": eye.project_ray_normal(at)}


## Where a ray meets the XY plane of [param pose], in its local space. Null if it does not.
static func _hit(ray: Dictionary, pose: Transform3D) -> Variant:
	var distance: Variant = _hit_distance(ray, pose)
	if distance == null:
		return null
	return pose.affine_inverse() * (ray.origin + ray.direction * distance)


static func _hit_distance(ray: Dictionary, pose: Transform3D) -> Variant:
	if ray.is_empty():
		return null
	var slope: float = pose.basis.z.dot(ray.direction)
	if absf(slope) < 0.000001:
		return null
	var distance: float = pose.basis.z.dot(pose.origin - ray.origin) / slope
	return distance if distance > 0.0 else null
