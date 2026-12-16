extends Node3D
## A deck, a hand and a row on the table: click or drag cards to play them and take them back.
##
## Turn on "Settings" to add players, piles and columns, and to tune how everything feels while you
## play. "Copy changes" puts your values on the clipboard for use in a game.

const PlayingCard := preload("res://addons/card_3d/examples/playing_card.gd")
const TuningPanel := preload("res://addons/card_3d/examples/playground/tuning_panel.gd")
const OrbitCamera := preload("res://addons/card_3d/examples/playground/orbit_camera.gd")

const MAX_PLAYERS := 6
const FIRST_TABLE_SIZE := Vector2(17.0, 8.2)  # half its width and depth
const SHAPES: PackedStringArray = ["Fan", "Line", "Column", "Pile"]
## In the order of CardZoneRules.DropMode.
const DROP_MODES: PackedStringArray = ["In between", "On the end", "On a card"]
## Name, lowest, highest and step of the settings that each shape has.
const SHAPE_SETTINGS: Array[Array] = [
	[
		["radius", "Radius (larger is flatter)", 2.0, 60.0, 0.5],
		["max_angle", "Widest angle (°)", 0.0, 180.0, 1.0],
		["card_angle", "Angle between cards (°)", 0.0, 45.0, 0.5],
	],
	[["max_width", "Widest", 2.0, 30.0, 0.1], ["gap", "Gap (below 0 overlaps)", -2.4, 3.0, 0.05]],
	[["step", "Step down", 0.0, 4.0, 0.05]],
	[],
]
const FEELS: Dictionary[String, Dictionary] = {
	"Default": {"zone.settle_time": 0.25, "zone.bounce": 0.08, "table.tilt": 1.2},
	"Snappy": {"zone.settle_time": 0.12, "zone.bounce": 0.0, "table.tilt": 0.6},
	"Floaty": {"zone.settle_time": 0.7, "zone.bounce": 0.03, "table.tilt": 2.0},
	"Bouncy": {"zone.settle_time": 0.4, "zone.bounce": 0.3, "table.tilt": 1.6},
}
const VIEWS: Dictionary[String, Dictionary] = {
	"Table": {"camera.around": 0, "camera.above": 55, "camera.distance": 22, "camera.fov": 50},
	"From above": {"camera.around": 0, "camera.above": 88, "camera.distance": 30, "camera.fov": 45},
	"Battle": {"camera.around": 0, "camera.above": 72, "camera.distance": 36, "camera.fov": 34},
	"Low": {"camera.around": 0, "camera.above": 32, "camera.distance": 21, "camera.fov": 55},
	"Whole table":
	{"camera.around": 0, "camera.above": 60, "camera.distance": 38, "camera.fov": 50},
}

var hands: Array[CardZone3D] = []
var all_cards: Array[CardNode3D] = []
var seat := 0  # the player whose hand is in front of the camera

var _seat_choice: OptionButton
var _work := 0  # dealing and stirring stop when something else starts
var _aim_mark := MeshInstance3D.new()  # glows behind the card that held cards are aimed at

@onready var table: CardTable3D = $Table
@onready var deck: CardZone3D = $Table/Deck
@onready var row: CardZone3D = $Table/Row
@onready var discard: CardZone3D = $Table/Discard
@onready var columns: Array[CardZone3D] = [$Table/Column1, $Table/Column2]
@onready var camera: OrbitCamera = $Camera3D
@onready var panel: TuningPanel = %Panel
@onready var status: Label = %Status


func _ready() -> void:
	hands.append($Table/Hand)
	_add_cards()
	_add_settings()
	_place_hands()

	deck.clicked.connect(func(_zone): draw_card())
	%Deal.pressed.connect(deal)
	%Sort.pressed.connect(sort_hands)
	%Gather.pressed.connect(gather)
	%Stir.pressed.connect(stir)
	%Reset.pressed.connect(panel.reset)
	%Copy.pressed.connect(_copy_changes)
	%ShowPanel.toggled.connect(_show_panel)
	_show_panel(false)
	camera.turned.connect(_turn_camera)
	camera.zoomed.connect(
		func(by): panel.set_value("camera.distance", panel.get_value("camera.distance") + by)
	)
	table.cards_moved.connect(
		func(move: CardMove): _say("Moved %d to %s" % [move.cards.size(), move.to_zone.name])
	)
	table.drop_rejected.connect(func(move: CardMove): _say("%s said no" % move.to_zone.name))
	table.cards_targeted.connect(_on_cards_targeted)
	table.drag_target_changed.connect(_on_drag_target_changed)
	_add_aim_mark()
	deal()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		table.cancel_drag()


## One card at a time to each player in turn.
func deal() -> void:
	var work := _start_work()
	for i in int(panel.get_value("deal.count")):
		for player in hands.size():
			if work != _work or player >= hands.size():
				return
			if deck.get_card_count() == 0:
				_say("The deck is empty")
				return
			_give_top_card(hands[player])
			var gap: float = panel.get_value("deal.gap")
			if gap > 0.0:
				await get_tree().create_timer(gap).timeout


func draw_card() -> void:
	if deck.get_card_count() == 0:
		gather()
	else:
		_give_top_card(hands[seat])


func sort_hands() -> void:
	for hand in hands:
		var cards := hand.get_cards()
		cards.sort_custom(
			func(a: PlayingCard, b: PlayingCard): return a.suit * 13 + a.rank < b.suit * 13 + b.rank
		)
		hand.set_order(cards)


## Puts everything but the solitaire columns back in the deck, shuffled.
func gather() -> void:
	_start_work()
	for zone: CardZone3D in hands + [row, discard]:
		_return_to_deck(zone)
	var shuffled := deck.get_cards()
	shuffled.shuffle()
	deck.set_order(shuffled)


## Moves cards about at random, to watch the motion without touching anything.
func stir() -> void:
	var work := _start_work()
	for i in 30:
		await get_tree().create_timer(0.12).timeout
		if work != _work:
			return
		if table.is_dragging():
			continue
		var places: Array[CardZone3D] = [row]
		if discard.visible:
			places.append(discard)
		places.append_array(hands)
		var filled := places.filter(func(zone): return zone.get_card_count() > 0)
		if filled.is_empty():
			_say("Deal some cards first")
			return
		var from: CardZone3D = filled.pick_random()
		places.erase(from)
		if row.rules.capacity > 0 and row.get_card_count() >= row.rules.capacity:
			places.erase(row)
		if places.is_empty():
			return
		var to: CardZone3D = places.pick_random()
		var card: CardNode3D = from.get_cards().pick_random()
		to.add_card(card, randi() % (to.get_card_count() + 1))


func _start_work() -> int:
	_work += 1
	return _work


func _give_top_card(hand: CardZone3D) -> void:
	var card: CardNode3D = deck.get_card(-1)
	card.face_up = true
	hand.add_card(card)


func _return_to_deck(zone: CardZone3D) -> void:
	var cards := zone.get_cards()
	for card in cards:
		card.face_up = false
	deck.add_cards(cards, -1, 0.02)


func _add_cards() -> void:
	for suit in 4:
		for rank in range(1, 14):
			var card := _make_card(suit, rank)
			card.face_up = false
	var cards := all_cards.duplicate()
	cards.shuffle()
	deck.add_cards(cards)


func _make_card(suit: int, rank: int) -> CardNode3D:
	var card := PlayingCard.new(suit, rank)
	card.clicked.connect(_on_card_clicked)
	all_cards.append(card)
	return card


## A click plays a card from a hand, or takes it back from the table.
func _on_card_clicked(card: CardNode3D) -> void:
	if hands.has(card.zone):
		if row.rules.capacity > 0 and row.get_card_count() >= row.rules.capacity:
			_say("The row is full")
		else:
			row.add_card(card)
	elif card.zone == row or card.zone == discard:
		hands[seat].add_card(card)


func _show_discard(value: bool) -> void:
	if not value:
		_return_to_deck(discard)
	discard.visible = value
	$DiscardSlot.visible = value


func _show_columns(value: bool) -> void:
	_start_work()
	for column in columns:
		column.visible = value
		if not value:
			_return_to_deck(column)
	if not value:
		return
	# There is a move to make: the black jack and what is on it go on the red queen
	for place: Array in [[0, 3, 13], [0, 2, 12], [0, 3, 11], [0, 2, 10], [1, 0, 13], [1, 1, 12]]:
		var card := all_cards[place[1] * 13 + place[2] - 1]
		card.face_up = true
		columns[place[0]].add_card(card)


func _add_settings() -> void:
	_add_player_settings()
	_add_shape_settings("Hand shape", "hand", func(): return hands, 0)
	_add_camera_settings()
	_add_motion_settings()
	_add_drag_settings()
	_add_shape_settings("Middle row", "row", func(): return [row], 1)
	_add_shape_settings("Columns", "column", func(): return columns, 2)
	_add_shape_settings("Deck and discard", "pile", func(): return [deck, discard], 3)
	_add_rule_settings()


func _add_player_settings() -> void:
	var box := panel.add_section("Players and piles", true)
	panel.add_switch(box, "table.discard", "Discard pile", false, _show_discard)
	panel.add_switch(box, "table.columns", "Solitaire columns", false, _show_columns)
	panel.add_slider(
		box, "players.count", "Players", Vector3(1, MAX_PLAYERS, 1), 1, _set_player_count
	)
	_seat_choice = panel.add_choice(box, "players.seat", "Sit at", ["Player 1"], 0, _sit_at)
	var ignore := func(_value): pass
	panel.add_slider(box, "deal.count", "Cards each deal", Vector3(1, 13, 1), 7, ignore)
	panel.add_slider(box, "deal.gap", "Time between cards (s)", Vector3(0, 1, 0.01), 0.08, ignore)
	var place := func(_value): _place_hands()
	panel.add_slider(box, "seat.height", "Hand height", Vector3(0, 10, 0.1), 3.5, place)
	panel.add_slider(box, "seat.lean", "Hand lean (90 is flat)", Vector3(0, 90, 1), 46, place)
	panel.add_slider(box, "seat.distance", "Hand distance", Vector3(5, 14, 0.1), 8.2, place)
	panel.add_slider(box, "seat.side_distance", "At the sides", Vector3(10, 25, 0.1), 17, place)


## Any group of zones can take any shape. Each shape keeps its own settings.
func _add_shape_settings(title: String, key: String, get_zones: Callable, shape: int) -> void:
	var box := panel.add_section(title)
	var first: CardZone3D = get_zones.call()[0]
	var layouts: Array[CardZoneLayout] = [
		CardFanLayout.new(), CardRowLayout.new(), CardCascadeLayout.new(), CardPileLayout.new()
	]
	layouts[shape] = first.layout
	var rows: Array[Array] = [[], [], [], []]
	var choose := func(index: int):
		for zone: CardZone3D in get_zones.call():
			zone.layout = layouts[index]
		for i in rows.size():
			for slider: Control in rows[i]:
				slider.visible = i == index

	panel.add_choice(box, key + ".shape", "Shape", SHAPES, shape, choose)
	for i in SHAPES.size():
		for setting: Array in SHAPE_SETTINGS[i]:
			rows[i].append(
				panel.add_slider(
					box,
					"%s.%s.%s" % [key, SHAPES[i].to_lower(), setting[0]],
					setting[1],
					Vector3(setting[2], setting[3], setting[4]),
					layouts[i].get(setting[0]),
					func(value): layouts[i].set(setting[0], value)
				)
			)
	panel.add_slider(
		box,
		key + ".depth_step",
		"Card thickness",
		Vector3(0.001, 0.2, 0.001),
		first.layout.depth_step,
		func(value):
			for layout in layouts:
				layout.depth_step = value
	)
	choose.call(shape)


func _add_camera_settings() -> void:
	var box := panel.add_section("Camera (right-drag, wheel)")
	panel.add_presets(box, VIEWS)
	panel.add_slider(
		box, "camera.above", "Height (90 is above)", Vector3(5, 90, 1), 55, _set_on_camera("above")
	)
	panel.add_slider(
		box, "camera.around", "Around", Vector3(-180, 180, 1), 0, _set_on_camera("around")
	)
	panel.add_slider(
		box, "camera.distance", "Distance", Vector3(8, 60, 0.5), 22, _set_on_camera("distance")
	)
	panel.add_slider(
		box, "camera.fov", "Field of view (°)", Vector3(15, 100, 1), 50, _set_on_camera("fov")
	)
	panel.add_slider(
		box,
		"camera.glide_time",
		"Glide time (s)",
		Vector3(0, 2, 0.05),
		0.25,
		_set_on_camera("glide_time")
	)


func _add_motion_settings() -> void:
	var box := panel.add_section("Motion")
	panel.add_presets(box, FEELS)
	panel.add_slider(
		box,
		"zone.settle_time",
		"Settle time (s)",
		Vector3(0, 2, 0.01),
		row.settle_time,
		_set_on_zones("settle_time")
	)
	panel.add_slider(
		box, "zone.bounce", "Bounce", Vector3(0, 0.5, 0.01), row.bounce, _set_on_zones("bounce")
	)
	panel.add_slider(
		box,
		"time.speed",
		"Slow motion",
		Vector3(0.05, 1, 0.05),
		1,
		func(value): Engine.time_scale = value
	)


func _add_drag_settings() -> void:
	var box := panel.add_section("Dragging and hover")
	for setting: Array in [
		["drag_height", "Drag height", Vector3(0, 6, 0.05)],
		["tilt", "Tilt while moving", Vector3(-6, 6, 0.1)],
		["max_tilt", "Most tilt (°)", Vector3(0, 80, 1)],
		["drag_threshold", "Drag starts after (px)", Vector3(0, 50, 1)],
	]:
		var property: String = setting[0]
		panel.add_slider(
			box,
			"table." + property,
			setting[1],
			setting[2],
			table.get(property),
			func(value): table.set(property, value)
		)

	var lift := all_cards[0].hover_lift
	for setting: Array in [
		["hover_lift:x", "Hover sideways", Vector3(-2, 2, 0.05), lift.x],
		["hover_lift:y", "Hover lift", Vector3(-2, 3, 0.05), lift.y],
		["hover_lift:z", "Hover towards you", Vector3(0, 3, 0.05), lift.z],
		["hover_scale", "Hover size", Vector3(0.5, 2, 0.01), all_cards[0].hover_scale],
	]:
		var property: String = setting[0]
		panel.add_slider(
			box,
			"card." + property.replace(":", "."),
			setting[1],
			setting[2],
			setting[3],
			func(value):
				for card in all_cards:
					card.set_indexed(property, value)
		)
	panel.add_slider(
		box,
		"zone.drop_margin",
		"Drop area margin",
		Vector3(0, 4, 0.05),
		row.drop_margin,
		_set_on_zones("drop_margin")
	)


func _add_rule_settings() -> void:
	var box := panel.add_section("Rules")
	panel.add_slider(
		box,
		"row.rules.capacity",
		"Row holds (0 is no limit)",
		Vector3(0, 20, 1),
		row.rules.capacity,
		func(value): row.rules.capacity = int(value)
	)
	panel.add_choice(
		box,
		"row.rules.drop_mode",
		"Drops on the row go",
		DROP_MODES,
		row.rules.drop_mode,
		func(value): row.rules.drop_mode = value
	)
	for setting: Array in [
		["allow_drag", "Take cards from hands"],
		["allow_drop", "Drop cards on hands"],
		["allow_reorder", "Reorder hands"],
	]:
		var property: String = setting[0]
		panel.add_switch(
			box,
			"hand.rules." + property,
			setting[1],
			true,
			func(value): hands[0].rules.set(property, value)
		)
	panel.add_choice(
		box,
		"hand.rules.drop_mode",
		"Drops on hands go",
		DROP_MODES,
		hands[0].rules.drop_mode,
		func(value): hands[0].rules.drop_mode = value
	)


func _set_on_camera(property: String) -> Callable:
	return func(value): camera.set(property, value)


func _set_on_zones(property: String) -> Callable:
	return func(value):
		for zone in _get_zones():
			zone.set(property, value)


func _get_zones() -> Array[CardZone3D]:
	var zones: Array[CardZone3D] = [deck, row, discard]
	return zones + hands + columns


func _show_panel(value: bool) -> void:
	%Scroll.visible = value
	%Bottom.visible = value
	# As tall as the window, or only as tall as the buttons
	panel.anchor_bottom = 1.0 if value else 0.0
	panel.offset_bottom = -panel.offset_top if value else panel.offset_top
	camera.covered_width = panel.get_rect().end.x if value else 0.0


func _turn_camera(by: Vector2) -> void:
	var around: float = panel.get_value("camera.around") - by.x
	panel.set_value("camera.around", wrapf(around, -180.0, 180.0))
	panel.set_value("camera.above", panel.get_value("camera.above") + by.y)


func _set_player_count(value: float) -> void:
	var count := int(value)
	_start_work()
	while hands.size() > count:
		var gone: CardZone3D = hands.pop_back()
		_return_to_deck(gone)
		gone.queue_free()
	while hands.size() < count:
		var hand := CardZone3D.new()
		hand.name = "Hand%d" % (hands.size() + 1)
		hand.layout = hands[0].layout
		hand.rules = hands[0].rules
		hand.settle_time = hands[0].settle_time
		hand.bounce = hands[0].bounce
		hand.drop_margin = hands[0].drop_margin
		table.add_child(hand)
		hands.append(hand)

	_seat_choice.clear()
	for i in count:
		_seat_choice.add_item("Player %d" % (i + 1))
	_sit_at(mini(seat, count - 1))
	_place_hands()


func _sit_at(index: int) -> void:
	seat = clampi(index, 0, hands.size() - 1)
	_seat_choice.select(seat)
	_place_hands()


## Spreads the hands evenly around the table, each facing its own player.
func _place_hands() -> void:
	var table_size := Vector2(
		panel.get_value("seat.side_distance"), panel.get_value("seat.distance")
	)
	var height: float = panel.get_value("seat.height")
	var lean := Basis(Vector3.RIGHT, -deg_to_rad(panel.get_value("seat.lean")))
	for i in hands.size():
		var place := _find_seat(i, table_size)
		hands[i].transform = place * Transform3D(lean, Vector3(0.0, height, 0.0))
	# The camera keeps to where the seat was at the start, so that moving a hand shows
	var camera_seat := _find_seat(seat, FIRST_TABLE_SIZE)
	camera.seat_angle = camera_seat.basis.get_euler().y
	camera.seat_target = camera_seat * Vector3(0.0, 0.0, 1.4 - FIRST_TABLE_SIZE.y)


## A place on the edge of the oval table, facing out. Players have the same length of edge each.
func _find_seat(index: int, table_size: Vector2) -> Transform3D:
	var edge := Curve3D.new()
	for i in 129:
		var angle := TAU * i / 128.0
		edge.add_point(Vector3(sin(angle) * table_size.x, 0.0, cos(angle) * table_size.y))
	var at := edge.sample_baked(edge.get_baked_length() * index / hands.size())
	var facing := atan2(at.x / table_size.x ** 2, at.z / table_size.y ** 2)
	return Transform3D(Basis(Vector3.UP, facing), at)


func _copy_changes() -> void:
	var changes := panel.describe_changes()
	if changes.is_empty():
		_say("Nothing has changed yet")
		return
	DisplayServer.clipboard_set(changes)
	_say("Copied %d changes" % changes.split("\n").size())


## In a zone whose drop mode is "On a card", dropping on a card turns it over. A game would attack
## it or cast a spell on it.
func _on_cards_targeted(move: CardMove) -> void:
	move.target_card.face_up = not move.target_card.face_up
	_say("Dropped %s on %s" % [move.cards[0].name, move.target_card.name])


## Shows the card that held cards are aimed at: yellow if the rules allow it, grey if not.
func _on_drag_target_changed(_zone: CardZone3D, is_allowed: bool, card: CardNode3D) -> void:
	_aim_mark.visible = card != null
	if not card:
		return
	# Half a card's step behind it, towards the zone's back, whichever way up the card is. Further
	# would put it in the slot under the row.
	var back := -card.zone.global_basis.z.normalized() * 0.005
	_aim_mark.global_transform = card.global_transform.translated(back)
	var paint: StandardMaterial3D = _aim_mark.mesh.material
	paint.albedo_color = Color(1.0, 0.85, 0.2, 0.9) if is_allowed else Color(0.6, 0.6, 0.6, 0.7)


func _add_aim_mark() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED  # a card face down is turned over
	var mesh := QuadMesh.new()
	mesh.size = all_cards[0].size + Vector2(0.3, 0.3)
	mesh.material = paint
	_aim_mark.mesh = mesh
	_aim_mark.visible = false
	add_child(_aim_mark)


func _say(text: String) -> void:
	status.text = text
