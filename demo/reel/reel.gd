extends Node
## A demo reel that plays itself: the original's flat table, the new angle, many hands, then
## solitaire and a creature battle.
##
## Every drag is made by mouse events pushed into the table's viewport, so the reel shows the real
## drag code, not an imitation. Play the scene to watch it, or record it with Movie Maker:
## [codeblock]
## godot --write-movie reel.avi --fixed-fps 60 --resolution 1920x1080 res://demo/reel/reel.tscn
## [/codeblock]
## When recording, the scene quits at the end. Otherwise it starts again.

const PlayingCard := preload("res://demo/playing_card.gd")
const Cursor := preload("res://demo/reel/reel_cursor.gd")
const ColumnLayout := preload("res://games/solitaire/column_layout.gd")
const CreatureCard := preload("res://games/battle/creature_card.gd")

const PLAYERS := 6
# Half the width and depth of the oval the hands sit on. Near a circle, so the ring of hands looks
# round from the camera rather than like a diamond.
const TABLE_SIZE := Vector2(14.0, 12.0)
const HAND_SIZE := 5  # cards each player is dealt; the rest of the deck stays in the middle
const HAND_HEIGHT := 3.5
const HAND_LEAN := 46.0  # degrees back from upright
const FLAT := -PI / 2.0  # turns a zone to lie on the table

# Where the camera looks from while the six hands are up
const RING_VIEW_AT := Vector3(0.0, 0.0, 0.0)
const RING_VIEW_PITCH := 74.0
const RING_VIEW_DISTANCE := 42.0
const ORBIT_PITCH := 40.0  # low, near the table, while the camera circles
const SUNK := 4.0  # how far under the table the game boards wait

const MARKER_COLOUR := Color(0.11, 0.27, 0.19)
const WOOD := Color(0.3, 0.19, 0.11)
const WOOD_SHADE := Color(0.19, 0.12, 0.07)

var cards: Array[CardNode3D] = []
var hands: Array[CardZone3D] = []

## The camera looks at [member look_at_point] from [member yaw] and [member pitch] degrees, from
## [member distance] away. The script tweens these.
var look_at_point := Vector3.ZERO
var yaw := 0.0
var pitch := 90.0
var distance := 16.0

var _view: SubViewport
var _camera: Camera3D
var _table: CardTable3D
var _deck: CardZone3D
var _row: CardZone3D
var _felt_paint: StandardMaterial3D
var _environment: Environment

var _solitaire: Node3D
var _stock: CardZone3D
var _waste: CardZone3D
var _columns: Array[CardZone3D] = []

var _battle: Node3D
var _battle_deck: CardZone3D
var _battle_hand: CardZone3D
var _lane: CardZone3D
var _enemy_zones: Array[CardZone3D] = []  # the ghost's, then the wisps'

var _cursor: Cursor
var _pointer := Vector2(-100.0, -100.0)
var _sent_pointer := Vector2.INF
var _is_down := false

var _caption: Label
var _caption_box: Control
var _title: Label
var _subtitle: Label
var _title_box: Control
var _curtain: ColorRect


func _ready() -> void:
	# The overlay is laid out for 1920 by 1080, and scales to the window
	get_window().content_scale_size = Vector2i(1920, 1080)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_build_view()
	_build_overlay()
	_build_table()
	_add_cards()
	_play.call_deferred()


func _exit_tree() -> void:
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED


func _process(_delta: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, -deg_to_rad(pitch))
	_camera.global_transform = Transform3D(turn, look_at_point + turn.z * distance)

	_cursor.position = _pointer
	if _pointer != _sent_pointer:
		_sent_pointer = _pointer
		var event := InputEventMouseMotion.new()
		event.position = _pointer
		event.global_position = _pointer
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if _is_down else 0
		_view.push_input(event)


# The script --------------------------------------------------------------------------------------


func _play() -> void:
	await _act_original()
	await _act_new_angle()
	await _act_many_hands()
	await _act_solitaire()
	await _act_battle()
	await _act_end()
	if Engine.get_write_movie_path() != "":
		get_tree().quit()
	else:
		get_tree().reload_current_scene()


## The view of the original's video: looking straight down at a flat table.
func _act_original() -> void:
	_curtain.color.a = 1.0
	_fade(_curtain, 0.0, 1.2)
	_show_title("Card3D", "3D cards for Godot")
	await _wait(2.6)
	_hide_title()
	await _wait(0.3)
	_deal_to(hands[0], 5, 0.12)
	await _wait(0.5)
	_deal_to(_row, 3, 0.12)
	await _wait(1.2)

	_say("Drag and drop")
	await _drag(_pick(hands[0], 1), _between.bind(_row, 1))
	await _drag(_pick(hands[0], 2), _between.bind(_row, 4))
	_say("Reorder")
	await _drag(_pick(hands[0], 0), _after.bind(hands[0]))
	await _drag(_pick(_row, 0), _between.bind(_row, 3))
	_say("Click to draw")
	await _click(_screen(_deck.global_position))
	await _wait(0.4)
	await _click(_screen(_deck.global_position))
	await _wait(0.6)
	await _drag(_pick(_row, 4), _between.bind(hands[0], 2))
	await _glide(Vector2(_size().x * 0.8, _size().y + 40.0), 0.6)
	_put_pointer_away()


## The camera tips over and the hand stands up to face it.
func _act_new_angle() -> void:
	_say("New: zones at any angle")
	var time := 2.6
	var tween := _tween(time)
	tween.tween_property(self, "pitch", 55.0, time)
	tween.tween_property(self, "distance", 30.0, time)
	tween.tween_property(self, "look_at_point", Vector3(0.0, 0.0, 3.2), time)
	tween.tween_property(hands[0], "transform", _seat(0, PLAYERS), time)
	tween.tween_property(_row, "position", Vector3(0.0, 0.0, -1.5), time)
	await tween.finished
	_fade(_cursor, 1.0, 0.3)
	await _drag(_pick(_row, 1), _between.bind(hands[0], 3))
	await _drag(_pick(hands[0], 0), _between.bind(_row, 2))


## Six players stand up around the table. Cards are dragged between them, then fly on their own.
func _act_many_hands() -> void:
	_put_pointer_away()
	_say("Gather")
	_gather(0.03)
	var time := 2.6
	var tween := _tween(time)
	tween.tween_property(_deck, "position", Vector3.ZERO, time)
	tween.tween_property(_row, "position", Vector3(0.0, -3.0, -1.5), time)
	tween.finished.connect(_row.hide)  # under the table, so it must not catch drags
	tween.tween_property(self, "look_at_point", RING_VIEW_AT, time)
	tween.tween_property(self, "pitch", RING_VIEW_PITCH, time)
	tween.tween_property(self, "distance", RING_VIEW_DISTANCE, time)
	for i in range(1, PLAYERS):
		var hand := _make_hand("Hand%d" % (i + 1))
		hand.transform = _seat(i, PLAYERS, 90.0, -3.0)
		tween.tween_property(hand, "transform", _seat(i, PLAYERS), time)
	await tween.finished

	_say("Any number of zones")
	await _deal_round(HAND_SIZE, 0.06)
	await _wait(0.6)

	# The hands lie down on the table, so dragging between them is not at a steep angle
	_say("Drag between hands")
	await _lean_hands(90.0, 0.02, RING_VIEW_PITCH, 1.4)
	_fade(_cursor, 1.0, 0.3)
	await _drag(_pick(hands[0], 2), _between.bind(hands[2], 2), 1.0)
	await _drag(_pick(hands[3], 1), _between.bind(hands[5], 3), 1.0)
	await _drag(_pick(hands[4], 4), _between.bind(hands[1], 1), 1.0)
	await _drag(_pick(hands[1], 0), _between.bind(hands[0], 4), 1.0)
	await _glide(Vector2(_size().x * 0.85, _size().y + 40.0), 0.5)
	_put_pointer_away()

	# The camera goes once round while the cards fly, and the hands stand up again
	var orbit := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	orbit.tween_property(self, "yaw", 360.0, 12.0)
	_lean_hands(HAND_LEAN, HAND_HEIGHT, ORBIT_PITCH, 2.0)

	_say("Sort")
	_sort_hands()
	await _wait(1.6)
	_say("Gather and shuffle")
	_gather(0.015)
	await _wait(2.0)
	_say("Deal again, faster")
	await _deal_round(HAND_SIZE, 0.025)
	await _wait(0.8)
	_say("Pass cards between hands")
	await _stir(70, 0.04)
	await _wait(0.8)
	_sort_hands()
	if orbit.is_running():
		await orbit.finished


## The hands sink, a solitaire board rises, and every card is gathered and dealt into it.
func _act_solitaire() -> void:
	_say("Solitaire")
	var time := 2.2
	var tween := _tween(time)
	tween.tween_property(self, "yaw", 360.0, time)
	tween.tween_property(self, "pitch", 78.0, time)
	tween.tween_property(self, "distance", 21.0, time)
	tween.tween_property(self, "look_at_point", Vector3(0.0, 0.0, -1.6), time)
	_solitaire.visible = true
	tween.tween_property(_solitaire, "position:y", 0.0, time)
	tween.tween_property(_deck, "position:y", -SUNK, time)
	for i in hands.size():
		tween.tween_property(hands[i], "transform", _seat(i, PLAYERS, 90.0, -SUNK), time)
	var stacked := _stack_solitaire()
	for card in stacked:
		card.face_up = false
	_stock.add_cards(stacked, -1, 0.012)
	await tween.finished
	await _wait(0.4)

	for i in _columns.size():
		_columns[i].add_cards(_stock.get_cards().slice(-i - 1), -1, 0.05)
		_columns[i].get_card(-1).face_up = true
		await _wait(0.18)
	await _wait(0.6)
	for i in 3:
		var card: CardNode3D = _stock.get_card(-1)
		card.face_up = true
		_waste.add_card(card)
		await _wait(0.3)
	# Two legal moves, as the stock was stacked for: the seven of hearts onto the eight of spades,
	# then the six of clubs onto it, which turns over the card under the six
	_fade(_cursor, 1.0, 0.3)
	await _drag(_waste.get_card(-1), _below.bind(_columns[3]))
	await _drag(_columns[5].get_card(-1), _below.bind(_columns[3]))
	await _wait(0.2)
	_columns[5].get_card(-1).face_up = true
	await _glide(Vector2(_size().x * 0.85, _size().y + 40.0), 0.5)
	_put_pointer_away()


## The felt turns to wood, and the solitaire board gives way to a creature battle.
func _act_battle() -> void:
	_say("Creature battle")
	var time := 2.2
	var tween := _tween(time)
	tween.tween_property(_solitaire, "position:y", -SUNK, time)
	_battle.visible = true
	tween.tween_property(_battle, "position:y", 0.0, time)
	tween.tween_property(_felt_paint, "albedo_color", WOOD, time)
	tween.tween_property(_environment, "background_color", Color(0.05, 0.04, 0.04), time)
	tween.tween_property(self, "pitch", 74.0, time)
	tween.tween_property(self, "distance", 18.5, time)
	tween.tween_property(self, "look_at_point", Vector3(0.0, 0.0, 0.7), time)
	await tween.finished
	_solitaire.visible = false
	_deal_creatures(5)
	await _wait(1.4)

	_fade(_cursor, 1.0, 0.3)
	await _drag(_pick(_battle_hand, 1), _screen(_lane.global_position))  # the dragon
	await _drag(_pick(_battle_hand, 1), _between.bind(_lane, 1))  # the spider
	await _wait(0.3)
	await _drag(_pick(_lane, 0), _screen(_enemy_zones[2].global_position))  # the dragon hits a wisp
	await _wait(1.0)
	await _glide(Vector2(_size().x * 0.85, _size().y + 40.0), 0.5)
	_put_pointer_away()


## Ends close on the battle hand.
func _act_end() -> void:
	_say("")
	var time := 2.4
	var tween := _tween(time)
	tween.tween_property(self, "pitch", 60.0, time)
	tween.tween_property(self, "distance", 9.5, time)
	# A little beyond the hand, so it sits low on the screen and the title is above it
	var beyond := _battle_hand.global_position + Vector3(0.0, 0.0, -1.5)
	tween.tween_property(self, "look_at_point", beyond, time)
	await tween.finished
	_show_title("Card3D", "")
	await _wait(3.5)
	_fade(_curtain, 1.0, 1.0)
	await _wait(1.2)


# Moves --------------------------------------------------------------------------------------------


## Turns every hand to [param lean] degrees back from upright at [param height], while the camera
## tips to [param camera_pitch].
func _lean_hands(lean: float, height: float, camera_pitch: float, time: float) -> void:
	var tween := _tween(time)
	tween.tween_property(self, "pitch", camera_pitch, time)
	for i in hands.size():
		tween.tween_property(hands[i], "transform", _seat(i, PLAYERS, lean, height), time)
	await tween.finished


func _deal_to(zone: CardZone3D, count: int, stagger: float) -> void:
	var top: Array[CardNode3D] = _deck.get_cards().slice(-count)
	top.reverse()
	for card in top:
		card.face_up = zone != _deck
	zone.add_cards(top, -1, stagger)


## One card at a time to each hand in turn, until each has [param count].
func _deal_round(count: int, gap: float) -> void:
	for round in count:
		for hand in hands:
			var card: CardNode3D = _deck.get_card(-1)
			card.face_up = true
			hand.add_card(card)
			await _wait(gap)


func _gather(stagger: float) -> void:
	var gathered: Array[CardNode3D] = []
	for zone: CardZone3D in hands + [_row]:
		gathered.append_array(zone.get_cards())
	gathered.shuffle()
	for card in gathered:
		card.face_up = false
	_deck.add_cards(gathered, -1, stagger)


func _sort_hands() -> void:
	for hand in hands:
		var sorted := hand.get_cards()
		sorted.sort_custom(
			func(a: PlayingCard, b: PlayingCard): return a.suit * 13 + a.rank < b.suit * 13 + b.rank
		)
		hand.set_order(sorted)


## Every card, in the order that deals a set solitaire game: the card each column shows, and
## three to draw, are chosen so that the act's moves are legal. Clubs 0, diamonds 1, hearts 2,
## spades 3.
func _stack_solitaire() -> Array[CardNode3D]:
	var showing: Array[Vector2i] = [
		Vector2i(1, 13),
		Vector2i(0, 2),
		Vector2i(1, 9),
		Vector2i(3, 8),
		Vector2i(2, 1),
		Vector2i(0, 6),
		Vector2i(2, 12),
	]
	var drawn: Array[Vector2i] = [Vector2i(3, 4), Vector2i(0, 11), Vector2i(2, 7)]
	var chosen: Array[CardNode3D] = []
	for wanted in showing + drawn:
		chosen.append(_playing_card(wanted.x, wanted.y))
	var rest: Array[CardNode3D] = cards.filter(func(card): return not chosen.has(card))
	rest.shuffle()

	# Listed from the top of the stock. Each column takes the next few cards, and shows the
	# first of them, which was on top.
	var from_top: Array[CardNode3D] = []
	for i in showing.size():
		from_top.append(chosen[i])
		for j in i:
			from_top.append(rest.pop_back())
	from_top.append_array(chosen.slice(showing.size()))
	from_top.append_array(rest)
	from_top.reverse()
	return from_top


func _playing_card(suit: int, rank: int) -> PlayingCard:
	for card: PlayingCard in cards:
		if card.suit == suit and card.rank == rank:
			return card
	return null


## Just below the last card of a column, where the next card goes.
func _below(column: CardZone3D) -> Vector2:
	var last := column.get_card(-1) as CardNode3D
	return _screen(last.global_position + Vector3(0.0, 0.0, 1.0))


func _deal_creatures(count: int) -> void:
	var top: Array[CardNode3D] = _battle_deck.get_cards().slice(-count)
	top.reverse()
	for card in top:
		card.face_up = true
	_battle_hand.add_cards(top, -1, 0.12)


## As in the battle game: a creature dropped on an enemy goes back to the lane and attacks it.
func _on_cards_moved(move: CardMove) -> void:
	if not _enemy_zones.has(move.to_zone):
		return
	var card: CreatureCard = move.cards[0]
	var target: CreatureCard = move.to_zone.get_card(0)
	_lane.add_cards([card], move.from_indices[0])
	card.snap_to_target()
	card.lunge(target.global_position, 0.4)
	_hurt(target, card.attack)
	_hurt(card, target.attack)


func _hurt(card: CreatureCard, amount: int) -> void:
	card.health -= amount
	card.float_text("-%d" % amount, CreatureCard.RED)
	card.shake()
	if card.health > 0:
		return
	_burst(card.global_position)
	card.zone.remove_cards([card])
	card.queue_free()


## Sparks, as in the battle game.
func _burst(at: Vector3) -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.16, 0.16)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.8, 0.85, 1.0)
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mesh.material = paint
	var sparks := CPUParticles3D.new()
	sparks.mesh = mesh
	sparks.amount = 28
	sparks.lifetime = 0.7
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 80.0
	sparks.gravity = Vector3(0.0, -6.0, 0.0)
	sparks.initial_velocity_min = 3.0
	sparks.initial_velocity_max = 7.0
	sparks.position = at + Vector3(0.0, 0.5, 0.0)  # before it is added, or it starts at 0
	_table.add_child(sparks)
	sparks.finished.connect(sparks.queue_free)


## Random cards from hand to hand.
func _stir(count: int, gap: float) -> void:
	for i in count:
		var from: CardZone3D = (
			hands.filter(func(hand): return hand.get_card_count() > 3).pick_random()
		)
		var to: CardZone3D = hands.pick_random()
		if to != from:
			to.add_card(from.get_cards().pick_random(), randi() % (to.get_card_count() + 1))
		await _wait(gap)


# The pointer --------------------------------------------------------------------------------------


## Picks a card up and drops it at a point on the screen, as a player would. [param to] is a
## point, or a Callable that gives one once the card is held: cards dealt just before may still
## be on their way, so a point taken from them early can miss the zone.
func _drag(card: CardNode3D, to: Variant, time := 0.8, hold := 0.15) -> void:
	await _glide(_screen(card.global_position), 0.45)
	await _wait(0.12)
	_press(true)
	var goal: Vector2 = to.call() if to is Callable else to
	await _glide(goal, time)
	await _wait(hold)
	_press(false)
	await _wait(0.3)


## The card at [param index] in a zone, or its last if the zone has fewer, with a warning: a
## drag earlier in the reel went somewhere the script did not expect.
func _pick(zone: CardZone3D, index: int) -> CardNode3D:
	if index >= zone.get_card_count():
		push_warning(
			"Reel: %s has %d cards, not %d" % [zone.name, zone.get_card_count(), index + 1]
		)
		return zone.get_card(-1)
	return zone.get_card(index)


func _click(at: Vector2) -> void:
	await _glide(at, 0.4)
	await _wait(0.1)
	_press(true)
	await _wait(0.08)
	_press(false)


## Moves the pointer along a gentle curve.
func _glide(to: Vector2, time: float) -> void:
	var from := _pointer
	if from.x < 0.0:
		from = Vector2(_size().x * 0.5, _size().y + 40.0)
	var bend := (to - from).orthogonal() * 0.15
	var middle := (from + to) / 2.0 + bend
	var move := func(t: float):
		var s := ease(t, -2.0)
		_pointer = from.lerp(middle, s).lerp(middle.lerp(to, s), s)
	var tween := create_tween()
	tween.tween_method(move, 0.0, 1.0, time)
	await tween.finished


## Hides the pointer and tells the table the mouse has left, as the real mouse leaving the window
## would. Otherwise the table keeps checking hover under the last place, and cards that the camera
## moves past it light up. The next pointer move brings hover back.
func _put_pointer_away() -> void:
	_fade(_cursor, 0.0, 0.3)
	_table.notification(NOTIFICATION_WM_MOUSE_EXIT)


func _press(down: bool) -> void:
	_is_down = down
	_cursor.pressed = down
	var event := InputEventMouseButton.new()
	event.position = _pointer
	event.global_position = _pointer
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	_view.push_input(event)


func _screen(point: Vector3) -> Vector2:
	return _camera.unproject_position(point)


## Between the card before [param index] and the one at it, as the zone shows them now.
func _between(zone: CardZone3D, index: int) -> Vector2:
	var list := zone.get_cards()
	if list.is_empty():
		return _screen(zone.global_position)
	if index <= 0:
		return _screen(list[0].global_position)
	if index >= list.size():
		return _after(zone)
	return (_screen(list[index - 1].global_position) + _screen(list[index].global_position)) / 2.0


func _after(zone: CardZone3D) -> Vector2:
	var last := zone.get_card(-1) as CardNode3D
	var right := last.global_basis.x.normalized() * 1.2
	return _screen(last.global_position + right)


func _size() -> Vector2:
	return Vector2(_view.size)


# Overlay ------------------------------------------------------------------------------------------


func _say(text: String) -> void:
	var tween := create_tween()
	tween.tween_property(_caption_box, "modulate:a", 0.0, 0.2)
	if text.is_empty():
		return
	tween.tween_callback(
		func():
			_caption.text = text
			_caption_box.reset_size()
	)
	tween.tween_property(_caption_box, "modulate:a", 1.0, 0.25)


func _show_title(text: String, under: String) -> void:
	_title.text = text
	_subtitle.text = under
	_subtitle.visible = not under.is_empty()
	_fade(_title_box, 1.0, 0.6)


func _hide_title() -> void:
	_fade(_title_box, 0.0, 0.5)


func _fade(item: CanvasItem, alpha: float, time: float) -> void:
	var property := "color:a" if item == _curtain else "modulate:a"
	create_tween().tween_property(item, property, alpha, time)


func _tween(time: float) -> Tween:
	var tween := create_tween().set_parallel()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_interval(time)
	return tween


func _wait(time: float) -> void:
	await get_tree().create_timer(time).timeout


# Building -----------------------------------------------------------------------------------------


func _build_view() -> void:
	var holder := SubViewportContainer.new()
	holder.name = "View"
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE  # only the script's pointer plays
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	_view = SubViewport.new()
	_view.msaa_3d = Viewport.MSAA_4X
	_view.handle_input_locally = true
	holder.add_child(_view)

	var world := Node3D.new()
	world.name = "World"
	_view.add_child(world)

	_camera = Camera3D.new()
	_camera.fov = 45.0
	world.add_child(_camera)
	_camera.make_current()

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.2, 0.5, 0.0)
	sun.light_energy = 0.7
	sun.shadow_enabled = true
	world.add_child(sun)

	var environment := Environment.new()
	_environment = environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.09, 0.2, 0.15)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.55
	var surroundings := WorldEnvironment.new()
	surroundings.environment = environment
	world.add_child(surroundings)

	var felt := _make_plane("Felt", Vector2(160, 160), Color(0.16, 0.36, 0.26), -0.02)
	_felt_paint = (felt.mesh as PlaneMesh).material
	world.add_child(felt)

	_table = CardTable3D.new()
	_table.name = "Table"
	_table.camera = _camera
	# A little above the default 1.0: a fast drag tips the card up to 35 degrees, which put a corner
	# just under the felt
	_table.drag_height = 1.3
	world.add_child(_table)


func _build_table() -> void:
	_deck = _make_zone("Deck", CardPileLayout.new())
	_deck.rules = CardZoneRules.new()
	_deck.rules.allow_drag = false
	_deck.rules.allow_drop = false
	# Too small to point at, so a card dragged over the deck is never shown refused there
	_deck.drop_size = Vector2(0.001, 0.001)
	_deck.position = Vector3(8.0, 0.0, -3.6)
	_deck.rotation.x = FLAT
	_deck.clicked.connect(func(_zone): _deal_to(hands[0], 1, 0.0))

	var line := CardRowLayout.new()
	line.max_width = 12.0
	line.gap = 0.4
	_row = _make_zone("Row", line)
	_row.position = Vector3(0.0, 0.0, -0.6)
	_row.rotation.x = FLAT
	_row.drop_size = Vector2(12.5, 4.3)

	var hand := _make_hand("Hand1")
	hand.position = Vector3(0.0, 0.0, 5.0)
	hand.rotation.x = FLAT

	_build_solitaire()
	_build_battle()
	_table.cards_moved.connect(_on_cards_moved)


## Laid out as in games/solitaire, under the table until its act.
func _build_solitaire() -> void:
	_solitaire = _make_board("Solitaire")
	var stock_rules := CardZoneRules.new()
	stock_rules.allow_drag = false
	stock_rules.allow_drop = false
	_stock = _make_board_zone(_solitaire, "Stock", CardPileLayout.new(), Vector2(-9.6, 6.0))
	_stock.rules = stock_rules
	_waste = _make_board_zone(_solitaire, "Waste", CardPileLayout.new(), Vector2(-6.4, 6.0))
	for i in 4:
		var at := Vector2(i * 3.2, 6.0)
		_make_board_zone(_solitaire, "Foundation%d" % (i + 1), CardPileLayout.new(), at)
	for i in 7:
		var at := Vector2(-9.6 + i * 3.2, 1.8)
		_columns.append(_make_board_zone(_solitaire, "Column%d" % (i + 1), ColumnLayout.new(), at))


## Laid out as in games/battle, under the table until its act.
func _build_battle() -> void:
	_battle = _make_board("Battle")
	var enemy_rules := CardZoneRules.new()
	enemy_rules.allow_insert = false
	enemy_rules.allow_drag = false
	for i in 3:
		var at := Vector2([0.0, -3.5, 3.5][i], 5.3)
		var zone := _make_board_zone(
			_battle, "Enemy%d" % (i + 1), CardPileLayout.new(), at, Vector2(2.7, 3.7), WOOD_SHADE
		)
		zone.rules = enemy_rules
		_enemy_zones.append(zone)
	var row := CardRowLayout.new()
	row.max_width = 16.5
	_lane = _make_board_zone(
		_battle, "Lane", row, Vector2(0.0, 0.7), Vector2(18.0, 4.3), WOOD_SHADE
	)
	_lane.drop_size = Vector2(18.0, 4.3)
	var fan := CardFanLayout.new()
	fan.radius = 18.0
	fan.card_angle = 6.0
	_battle_hand = _make_board_zone(_battle, "Hand", fan, Vector2(0.0, -5.0), Vector2.ZERO)
	_battle_hand.position.z = 2.5
	_battle_deck = _make_board_zone(_battle, "Deck", CardPileLayout.new(), Vector2(12.2, 0.7))
	var deck_rules := CardZoneRules.new()
	deck_rules.allow_drag = false
	deck_rules.allow_drop = false
	_battle_deck.rules = deck_rules


## A board that lies on the table, starting under it.
func _make_board(board_name: String) -> Node3D:
	var board := Node3D.new()
	board.name = board_name
	board.rotation.x = FLAT
	board.position.y = -SUNK
	# Hidden while under the table: the table does not block the pointer, so a hidden zone is the
	# only kind a drag cannot pick from below
	board.visible = false
	_table.add_child(board)
	return board


## A zone at [param at] on a board, with a marker of [param marker_size] under it. Card sized if
## not given, none if zero.
func _make_board_zone(
	board: Node3D,
	zone_name: String,
	layout: CardZoneLayout,
	at: Vector2,
	marker_size := Vector2(2.6, 3.6),
	colour := MARKER_COLOUR
) -> CardZone3D:
	var zone := CardZone3D.new()
	zone.name = zone_name
	zone.layout = layout
	zone.position = Vector3(at.x, at.y, 0.0)
	board.add_child(zone)
	if marker_size != Vector2.ZERO:
		var quad := QuadMesh.new()
		quad.size = marker_size
		var paint := StandardMaterial3D.new()
		paint.albedo_color = colour
		paint.roughness = 1.0
		quad.material = paint
		var marker := MeshInstance3D.new()
		marker.mesh = quad
		marker.position.z = -0.03
		zone.add_child(marker)
	return zone


func _make_zone(zone_name: String, layout: CardZoneLayout) -> CardZone3D:
	var zone := CardZone3D.new()
	zone.name = zone_name
	zone.layout = layout
	_table.add_child(zone)
	return zone


func _make_hand(hand_name: String) -> CardZone3D:
	var hand := _make_zone(hand_name, CardFanLayout.new())
	hands.append(hand)
	return hand


func _make_plane(
	plane_name: String, plane_size: Vector2, colour: Color, height: float
) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 1.0
	var plane := PlaneMesh.new()
	plane.size = plane_size
	plane.material = material
	var mesh := MeshInstance3D.new()
	mesh.name = plane_name
	mesh.mesh = plane
	mesh.position.y = height
	return mesh


func _add_cards() -> void:
	for suit in 4:
		for rank in range(1, 14):
			var card := PlayingCard.new(suit, rank)
			card.face_up = false
			cards.append(card)
	var shuffled := cards.duplicate()
	shuffled.shuffle()
	_deck.add_cards(shuffled)
	for card in cards:
		card.snap_to_target()

	# Listed from the top of the battle deck, so the hand is dealt in this order: the act drags the
	# dragon, then the spider
	var creatures: Array[CardNode3D] = []
	for kind: String in ["owl", "dragon", "spider", "devil", "turtle", "fireball"]:
		var creature := CreatureCard.new(kind)
		creature.face_up = false
		creatures.push_front(creature)
	_battle_deck.add_cards(creatures)
	for i in _enemy_zones.size():
		var enemy := CreatureCard.new("ghost" if i == 0 else "wisp")
		enemy.hover_lift = Vector3.ZERO
		enemy.hover_scale = 1.0
		_enemy_zones[i].add_card(enemy)


## A place on the edge of the oval table, facing out, with the hand [param lean] degrees back from
## upright and [param height] above the table. A lean of 90 lies it flat.
func _seat(index: int, count: int, lean := HAND_LEAN, height := HAND_HEIGHT) -> Transform3D:
	var edge := Curve3D.new()
	for i in 129:
		var angle := TAU * i / 128.0
		edge.add_point(Vector3(sin(angle) * TABLE_SIZE.x, 0.0, cos(angle) * TABLE_SIZE.y))
	var at := edge.sample_baked(edge.get_baked_length() * index / count)
	var facing := atan2(at.x / TABLE_SIZE.x ** 2, at.z / TABLE_SIZE.y ** 2)
	var place := Transform3D(Basis(Vector3.UP, facing), at)
	var tip := Basis(Vector3.RIGHT, -deg_to_rad(lean))
	return place * Transform3D(tip, Vector3(0.0, height, 0.0))


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_caption_box = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	style.set_corner_radius_all(10)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 12
	style.content_margin_bottom = 14
	_caption_box.add_theme_stylebox_override("panel", style)
	_caption_box.modulate.a = 0.0
	_caption_box.position = Vector2(48.0, 40.0)
	layer.add_child(_caption_box)
	_caption = _make_label(46)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_caption_box.add_child(_caption)

	_title_box = Control.new()
	_title_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_box.modulate.a = 0.0
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_title_box)
	var band := ColorRect.new()
	band.color = Color(0.0, 0.0, 0.0, 0.4)
	band.anchor_right = 1.0
	band.anchor_top = 0.5
	band.anchor_bottom = 0.5
	band.offset_top = -170.0
	band.offset_bottom = 170.0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.add_child(band)
	var lines := VBoxContainer.new()
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.add_child(lines)
	_title = _make_label(150)
	_title.add_theme_constant_override("outline_size", 24)
	lines.add_child(_title)
	_subtitle = _make_label(44)
	lines.add_child(_subtitle)

	_cursor = Cursor.new()
	layer.add_child(_cursor)

	_curtain = ColorRect.new()
	_curtain.color = Color(0.0, 0.0, 0.0, 0.0)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.6))
	label.add_theme_constant_override("outline_size", 8)
	return label
