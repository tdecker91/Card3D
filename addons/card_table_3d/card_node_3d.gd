@tool
@icon("res://addons/card_table_3d/icons/card_node_3d.svg")
class_name CardNode3D
extends Node3D
## A card. Put your own meshes inside it, facing +Z, and add it to a [CardZone3D].
##
## The zone decides where the card belongs, and the card moves itself there. While it is in a zone,
## the library controls the card's own transform, and never touches the nodes inside it.
## [br][br]
## A card that is placed inside a zone in the editor joins that zone when the game starts.

## The player clicked the card without dragging it.
signal clicked(card: CardNode3D)
## The mouse came over the card or left it, or [method CardTable3D.highlight] was used.
signal hover_changed(card: CardNode3D, hovered: bool)
## The card has arrived where its zone wants it.
signal settled(card: CardNode3D)

const Spring := preload("res://addons/card_table_3d/internal/card_spring.gd")

## Width and height of the card. Used to space cards out and to find the one under the mouse.
@export var size := Vector2(2.5, 3.5):
	set(value):
		size = value
		update_configuration_warnings()
		if _zone:
			_zone._on_card_resized(self)
## Turns the card over, with an animation.
@export var face_up := true:
	set(value):
		face_up = value
		_wake()

@export_group("Hover")
## How far the card moves while the mouse is over it. Z is towards the player.
@export var hover_lift := Vector3(0.0, 0.7, 0.15)
## How much larger the card is while the mouse is over it. 1 is its normal size.
@export var hover_scale := 1.15

## The zone this card is in, or null.
var zone: CardZone3D:
	get:
		return _zone

# Everything below is also used by CardZone3D and CardTable3D, and is not for games.

# The card's pose, relative to its zone, is _spring.value (position) and _rotation. Hover, flip and
# tilt are kept apart and only added when the node's transform is written, so they never disturb
# the pose or each other.
var _zone: CardZone3D
var _spring := Spring.new()
var _rotation := Quaternion.IDENTITY
var _target := Transform3D.IDENTITY

var _is_hovered := false
var _is_held := false  # a drag is moving this card, so it ignores its target
var _is_travelling := false
var _is_changing_parent := false
var _appears_in_place := false  # new cards start in their slot instead of flying in
var _time_until_move := 0.0  # seconds before it flies to its slot in a new zone.

var _hover_amount := 0.0
var _flip_amount := 0.0  # 0 is face up, 1 is face down
var _tilt := Vector2.ZERO  # radians around local x and y
var _tilt_goal := Vector2.ZERO

# While held, how far the card still is from where the drag wants it
var _is_hold_new := false
var _hold_offset := Vector3.ZERO
var _hold_twist := Quaternion.IDENTITY


# Used instead of _ready and _process. If a game's card script had its own _ready or _process, Godot
# would run that one and skip ours. With _notification, Godot runs both.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_READY:
			if Engine.is_editor_hint():
				set_notify_local_transform(true)  # for the warning about scale
			_flip_amount = 0.0 if face_up else 1.0
			if _zone:
				_write_transform()
		NOTIFICATION_INTERNAL_PROCESS:
			_advance(get_process_delta_time())
		NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
			update_configuration_warnings()
		NOTIFICATION_UNPARENTED:
			# Freed, or moved elsewhere by the game without asking the zone.
			if not _is_changing_parent and is_instance_valid(_zone):
				var old_zone := _zone
				_zone = null
				old_zone._on_card_lost(self)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = []
	if size.x <= 0.0 or size.y <= 0.0:
		warnings.append("Size must be larger than zero, or the card cannot be clicked or dragged.")
	if not scale.is_equal_approx(Vector3.ONE):
		warnings.append(
			"The zone overwrites the card's own scale. Scale the nodes inside the card instead."
		)
	return warnings


## Moves the card for one frame. Runs until it has nothing left to do.
func _advance(delta: float) -> void:
	if not _zone:  # the card is the game's to move
		_flip_amount = 0.0 if face_up else 1.0
		set_process_internal(false)
		return
	if _time_until_move > 0.0:
		_time_until_move -= delta
		return

	var is_moving_to_slot := false
	if not _is_held:
		is_moving_to_slot = _approach_target(delta)

	var flip_goal := 0.0 if face_up else 1.0
	var settle_time := _zone.settle_time
	_hover_amount = _approach(_hover_amount, 1.0 if _is_hovered else 0.0, settle_time * 0.5, delta)
	_flip_amount = _approach(_flip_amount, flip_goal, settle_time, delta)
	_tilt.x = _approach(_tilt.x, _tilt_goal.x, settle_time * 0.6, delta)
	_tilt.y = _approach(_tilt.y, _tilt_goal.y, settle_time * 0.6, delta)

	_write_transform()

	if is_moving_to_slot or _is_held:
		return
	if _is_travelling:
		_is_travelling = false
		settled.emit(self)
		return
	if (
		_hover_amount == (1.0 if _is_hovered else 0.0)
		and _flip_amount == flip_goal
		and _tilt == _tilt_goal
	):
		set_process_internal(false)


## Finishes all movement at once.
func snap_to_target() -> void:
	_time_until_move = 0.0
	_spring.value = _target.origin
	_spring.velocity = Vector3.ZERO
	_rotation = _target.basis.get_rotation_quaternion()
	_hover_amount = 1.0 if _is_hovered else 0.0
	_flip_amount = 0.0 if face_up else 1.0
	_tilt = _tilt_goal
	if _zone:
		_write_transform()


func _enter_zone(new_zone: CardZone3D, delay: float) -> void:
	var had_parent := get_parent() != null
	var can_place := new_zone.is_inside_tree() and (is_inside_tree() or not had_parent)
	_appears_in_place = (
		not can_place
		or (not had_parent and transform == Transform3D.IDENTITY)
		or (not _zone and get_parent() == new_zone)
	)  # placed there in the editor

	# Keep the card where it is in the world. A card without a parent is placed by its transform.
	var pose := transform
	var speed := Vector3.ZERO
	if _zone:
		pose = Transform3D(Basis(_rotation), _spring.value)
		speed = _spring.velocity
	if had_parent and can_place:
		var parent_transform := (
			(get_parent() as Node3D).global_transform
			if get_parent() is Node3D
			else Transform3D.IDENTITY
		)
		pose = parent_transform * pose
		speed = parent_transform.basis * speed

	_zone = new_zone
	if get_parent() != new_zone:
		_is_changing_parent = true
		if had_parent:
			get_parent().remove_child(self)
		new_zone.add_child(self)
		_is_changing_parent = false

	# Measure the card's place and speed from the new zone, so that it stays put on screen and flies
	# to its slot from there.
	if can_place:
		var to_zone := new_zone.global_transform.affine_inverse()
		pose = to_zone * pose
		_spring.value = pose.origin
		_spring.velocity = to_zone.basis * speed
		_rotation = pose.basis.get_rotation_quaternion()
		_write_transform()  # or it may be drawn once at its old place in the new zone
	_time_until_move = delay
	_wake()


func _leave_zone() -> void:
	var pose := Transform3D(Basis(_rotation), _spring.value)
	if _zone.is_inside_tree():
		pose = _zone.global_transform * pose
	_zone = null
	_is_changing_parent = true
	get_parent().remove_child(self)
	_is_changing_parent = false
	_hover_amount = 0.0
	transform = pose.orthonormalized()


func _set_target(target: Transform3D) -> void:
	if _appears_in_place or not is_inside_tree():
		_appears_in_place = false
		_target = target
		snap_to_target()
		return
	if target == _target and not _is_travelling and _spring.value == target.origin:
		return

	_target = target
	_is_travelling = true
	_wake()


## For a card that was dropped on a new zone but is still a child of its old one, until the game
## confirms the move. When either zone moves, this keeps the card in its place on the new zone.
## [param change] is the correction, relative to the old zone.
func _correct_for_zone_move(change: Transform3D) -> void:
	_spring.value = change * _spring.value
	_spring.velocity = change.basis * _spring.velocity
	_rotation = (change.basis.get_rotation_quaternion() * _rotation).normalized()
	_target = change * _target
	_write_transform()


func _set_hovered(value: bool) -> void:
	if value == _is_hovered:
		return
	_is_hovered = value
	_wake()
	hover_changed.emit(self, value)


## Places a held card. Exact once it has caught up, so that the card stays under the pointer.
func _hold_at(
	world_position: Vector3, world_rotation: Quaternion, tilt: Vector2, delta: float
) -> void:
	var to_zone := _zone.global_transform.affine_inverse()
	var goal := to_zone.basis.get_rotation_quaternion() * world_rotation
	var place := to_zone * world_position
	if _is_hold_new:
		_is_hold_new = false
		_hold_offset = _spring.value - place
		_hold_twist = (goal.inverse() * _rotation).normalized()

	var blend := _blend(_zone.settle_time * 0.6, delta)
	_hold_offset = _hold_offset.lerp(Vector3.ZERO, blend)
	_hold_twist = _hold_twist.slerp(Quaternion.IDENTITY, blend)
	_spring.value = place + _hold_offset
	_spring.velocity = Vector3.ZERO
	_rotation = (goal * _hold_twist).normalized()
	_tilt_goal = tilt
	_wake()


## The place to hold the card at is about to jump. Follow smoothly.
func _ease_into_hold() -> void:
	_is_hold_new = true


func _set_held(value: bool) -> void:
	_is_held = value
	_is_hold_new = value
	_time_until_move = 0.0
	_tilt_goal = Vector2.ZERO
	_is_travelling = true
	_wake()


func _wake() -> void:
	set_process_internal(true)


## Returns true while the card still has some way to go.
func _approach_target(delta: float) -> bool:
	var goal := _target.origin
	# Up is where the card will face. That is not the zone's up for a card shown in another zone.
	var up := _target.basis.z.normalized()
	var height := (_spring.value - goal).dot(up)
	_spring.advance(goal, _zone.settle_time, _zone.bounce, delta)

	# Rise over other cards at once, but sink among them gently and without bouncing through them.
	height = maxf(0.0, lerpf(height, 0.0, _blend(_zone.settle_time, delta)))
	_spring.value += up * (height - (_spring.value - goal).dot(up))
	_spring.velocity -= up * _spring.velocity.dot(up)

	var rotation_goal := _target.basis.get_rotation_quaternion()
	_rotation = _rotation.slerp(rotation_goal, _blend(_zone.settle_time, delta)).normalized()

	if (
		_spring.value.distance_to(goal) < 0.005
		and _spring.velocity.length() < 0.05
		and _rotation.angle_to(rotation_goal) < 0.002
	):
		_spring.value = goal
		_spring.velocity = Vector3.ZERO
		_rotation = rotation_goal
		return false
	return true


func _write_transform() -> void:
	var pose := Transform3D(Basis(_rotation), _spring.value)
	if _tilt != Vector2.ZERO:
		pose.basis *= Basis(Vector3(_tilt.x, _tilt.y, 0.0).normalized(), _tilt.length())

	# The card stands on its edge half way through a flip, so lift it clear of the table.
	var lift := hover_lift * _hover_amount
	lift.z += sin(_flip_amount * PI) * size.x * 0.5
	pose = pose.translated_local(lift)
	pose.basis *= Basis(Vector3.UP, _flip_amount * PI)
	transform = pose.scaled_local(Vector3.ONE * lerpf(1.0, hover_scale, _hover_amount))


static func _approach(from: float, to: float, settle_time: float, delta: float) -> float:
	var result := lerpf(from, to, _blend(settle_time, delta))
	return to if absf(result - to) < 0.001 else result


## How much of the remaining distance to cover this frame, the same at any frame rate.
static func _blend(settle_time: float, delta: float) -> float:
	return 1.0 if settle_time <= 0.0 else 1.0 - exp(-4.0 * delta / settle_time)
