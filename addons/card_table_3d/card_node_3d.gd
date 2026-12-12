class_name CardNode3D
extends Node3D
## A card. Put your own meshes inside it, facing +Z, and add it to a [CardZone3D].
##
## The zone decides where the card belongs, and the card moves itself there. While it is in a zone,
## the library controls the card's own transform, and never touches the nodes inside it.

## The player clicked the card without dragging it.
signal clicked(card: CardNode3D)
signal hover_changed(card: CardNode3D, hovered: bool)
## The card has arrived where its zone wants it.
signal settled(card: CardNode3D)

const Spring := preload("res://addons/card_table_3d/internal/card_spring.gd")

## Width and height of the card. Used to space cards out and to find the one under the mouse.
@export var size := Vector2(2.5, 3.5)
## Turns the card over, with an animation.
@export var face_up := true:
	set(value):
		face_up = value
		_wake()

@export_group("Hover")
## How far the card moves while the mouse is over it. Z is towards the player.
@export var hover_lift := Vector3(0.0, 0.7, 0.15)
@export var hover_scale := 1.15

## The zone this card is in, or null.
var zone: CardZone3D:
	get:
		return _zone

# Everything below is also used by CardZone3D and CardTable3D, and is not for games.

# The pose is where the card is, relative to its zone. Hover, flip and tilt are added on top of it
# when the node's transform is written, so they never disturb each other.
var _zone: CardZone3D
var _spring := Spring.new()
var _rotation := Quaternion.IDENTITY
var _target := Transform3D.IDENTITY

var _is_hovered := false
var _is_held := false  # a drag is moving this card, so it ignores its target
var _is_travelling := false
var _is_changing_parent := false
var _appears_in_place := false  # new cards start in their slot instead of flying in
var _delay := 0.0

var _hover_amount := 0.0
var _flip_amount := 0.0  # 0 is face up, 1 is face down
var _tilt := Vector2.ZERO  # radians around local x and y
var _tilt_goal := Vector2.ZERO

# While held, how far the card still is from where the drag wants it
var _is_hold_new := false
var _hold_offset := Vector3.ZERO
var _hold_twist := Quaternion.IDENTITY


func _ready() -> void:
	_flip_amount = 0.0 if face_up else 1.0
	if _zone:
		_write_transform()


func _notification(what: int) -> void:
	# Freed, or moved elsewhere by the game without asking the zone.
	if what == NOTIFICATION_UNPARENTED and not _is_changing_parent and is_instance_valid(_zone):
		var old_zone := _zone
		_zone = null
		old_zone._on_card_lost(self)


func _process(delta: float) -> void:
	if _delay > 0.0:
		_delay -= delta
		return

	var is_busy := false
	if _zone and not _is_held:
		is_busy = _approach_target(delta)

	var flip_goal := 0.0 if face_up else 1.0
	var settle_time := _zone.settle_time if _zone else 0.0
	_hover_amount = _approach(_hover_amount, 1.0 if _is_hovered else 0.0, settle_time * 0.5, delta)
	_flip_amount = _approach(_flip_amount, flip_goal, settle_time, delta)
	_tilt.x = _approach(_tilt.x, _tilt_goal.x, settle_time * 0.6, delta)
	_tilt.y = _approach(_tilt.y, _tilt_goal.y, settle_time * 0.6, delta)

	_write_transform()

	if is_busy or _is_held:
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
		set_process(false)


## Finishes all movement at once.
func snap_to_target() -> void:
	_delay = 0.0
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
	_appears_in_place = not can_place or (not had_parent and transform == Transform3D.IDENTITY)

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

	if can_place:
		var to_zone := new_zone.global_transform.affine_inverse()
		pose = to_zone * pose
		_spring.value = pose.origin
		_spring.velocity = to_zone.basis * speed
		_rotation = pose.basis.get_rotation_quaternion()
	_delay = delay
	_wake()


func _leave_zone() -> void:
	var pose := Transform3D(Basis(_rotation), _spring.value)
	if _zone.is_inside_tree():
		pose = _zone.global_transform * pose
	_zone = null
	_is_changing_parent = true
	get_parent().remove_child(self)
	_is_changing_parent = false
	_is_hovered = false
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
	_delay = 0.0
	_tilt_goal = Vector2.ZERO
	_is_travelling = true
	_wake()


func _wake() -> void:
	set_process(true)


## Returns true while the card still has some way to go.
func _approach_target(delta: float) -> bool:
	var goal := _target.origin
	var depth := _spring.value.z
	_spring.advance(goal, _zone.settle_time, _zone.bounce, delta)

	# Rise over other cards at once, but sink among them gently and without bouncing through them.
	_spring.value.z = maxf(goal.z, lerpf(depth, goal.z, _blend(_zone.settle_time, delta)))
	_spring.velocity.z = 0.0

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
