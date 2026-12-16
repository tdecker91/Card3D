extends Node3D
## Cards leap off the foundations and bounce away, leaving a trail, like the old Windows solitaire.
##
## The real cards stay in their zones and are only hidden, so the game does not notice and
## [method stop] can put everything back at any moment.

signal finished

const STEP := 1.0 / 45.0  # seconds between two pictures in a trail
const LAUNCH_GAP := 0.65
const GRAVITY := 30.0
const MAX_TRAIL := 600
const DEPTH := 0.0005  # every picture lies just in front of the one before

var is_playing := false

var _waiting: Array[CardNode3D] = []  # next to go last
var _hidden: Array[CardNode3D] = []
var _flying: Array[Dictionary] = []
var _time_to_launch := 0.0
var _time_left := 0.0
var _pictures := 0


func _process(delta: float) -> void:
	if not is_playing:
		return
	_time_left += minf(delta, 0.1)
	while _time_left >= STEP and is_playing:
		_time_left -= STEP
		_advance()


## A click or touch ends it. This node is below the table in the scene, so it is asked first.
func _unhandled_input(event: InputEvent) -> void:
	var is_press := event is InputEventMouseButton or event is InputEventScreenTouch
	if is_playing and is_press and event.is_pressed():
		stop()
		get_viewport().set_input_as_handled()


## Kings first, one from each foundation in turn.
func play(foundations: Array[CardZone3D]) -> void:
	stop()
	for i in foundations[0].get_card_count():
		for zone_index in range(foundations.size() - 1, -1, -1):
			_waiting.append(foundations[zone_index].get_card(i))
	_time_to_launch = 0.0
	_time_left = 0.0
	_pictures = 0
	is_playing = true


## Clears the trails and shows the cards again.
func stop() -> void:
	is_playing = false
	for child in get_children():
		child.queue_free()
	for card in _hidden:
		if is_instance_valid(card):
			card.show()
	_waiting.clear()
	_hidden.clear()
	_flying.clear()


func _advance() -> void:
	_time_to_launch -= STEP
	if _time_to_launch <= 0.0 and not _waiting.is_empty():
		_time_to_launch = LAUNCH_GAP
		_launch(_waiting.pop_back())

	var area := _get_visible_area()
	for flight in _flying.duplicate():
		flight.speed.y -= GRAVITY * STEP
		flight.at += flight.speed * STEP
		if flight.at.y < area.position.y and flight.speed.y < 0.0:
			flight.at.y = area.position.y
			flight.speed.y *= -randf_range(0.75, 0.88)
		if flight.at.x < area.position.x or flight.at.x > area.end.x:
			_flying.erase(flight)
		else:
			_add_picture(flight)
	if _flying.is_empty() and _waiting.is_empty():
		is_playing = false
		finished.emit()


func _launch(card: CardNode3D) -> void:
	var trail := MultiMesh.new()
	trail.transform_format = MultiMesh.TRANSFORM_3D
	trail.mesh = (card.get_child(0) as MeshInstance3D).mesh
	trail.instance_count = MAX_TRAIL
	trail.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = trail
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-100, -100, -10), Vector3(200, 200, 20))
	add_child(node)

	var start := to_local(card.global_position)
	var sideways := randf_range(4.0, 11.0) * (1.0 if randf() < 0.3 else -1.0)
	var speed := Vector2(sideways, randf_range(-2.0, 9.0))
	_flying.append({"trail": trail, "at": Vector2(start.x, start.y), "speed": speed})
	card.hide()
	_hidden.append(card)


func _add_picture(flight: Dictionary) -> void:
	var trail: MultiMesh = flight.trail
	if trail.visible_instance_count == MAX_TRAIL:
		return
	var at := Vector3(flight.at.x, flight.at.y, 0.2 + _pictures * DEPTH)
	trail.set_instance_transform(trail.visible_instance_count, Transform3D(Basis.IDENTITY, at))
	trail.visible_instance_count += 1
	_pictures += 1


## Where cards can be: they land on the bottom of the screen, and are gone past its sides.
func _get_visible_area() -> Rect2:
	var camera := get_viewport().get_camera_3d()
	var size := get_viewport().get_visible_rect().size
	var half_card := Vector2(1.25, 1.75)
	var plane := global_transform * Plane(Vector3.BACK, 0.0)
	var corners: Array[Vector3] = []
	for corner: Vector2 in [Vector2(0.5, 1.0), Vector2.ZERO, Vector2(1.0, 0.0)]:
		var pixel := corner * size
		var hit: Variant = plane.intersects_ray(
			camera.project_ray_origin(pixel), camera.project_ray_normal(pixel)
		)
		if hit == null:
			return Rect2(-20.0, -9.5, 40.0, 30.0)
		corners.append(to_local(hit))
	var left := corners[1].x - half_card.x
	var right := corners[2].x + half_card.x
	return Rect2(left, corners[0].y + half_card.y, right - left, 100.0)
