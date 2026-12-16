extends CardNode3D
## A creature or spell with live numbers on it.
##
## Everything visible is inside a "body" node, so that the game can make a card lunge or shake
## without getting in the way of the library, which moves the card itself.

enum Edge { NONE, READY, TARGET, AIMED }

const Cards := preload("res://addons/card_3d/examples/battle/cards.gd")
const BACK := Color(0.2, 0.22, 0.42)
const BACK_CENTRE := Color(0.3, 0.33, 0.6)
const GOLD := Color(0.95, 0.75, 0.2)
const RED := Color(0.9, 0.25, 0.2)
const GREEN := Color(0.4, 0.9, 0.3)
const BLUE := Color(0.35, 0.65, 1.0)
const EDGE_COLORS: Array[Color] = [GREEN, GREEN, RED, Color(1.0, 0.85, 0.3)]

var kind: String
var cost: int
var attack: int:
	set(value):
		attack = value
		_attack_label.text = str(value)
var health: int:
	set(value):
		health = value
		_health_label.text = str(maxi(value, 0))
## Damage it takes at the start of every enemy turn.
var poison := 0:
	set(value):
		poison = value
		_health_label.modulate = GREEN if poison > 0 else RED
## The player may drag it now. Shown by a green edge.
var is_ready := false:
	set(value):
		is_ready = value
		edge = Edge.READY if value else Edge.NONE
var is_on_board := false
var edge := Edge.NONE:
	set(value):
		var is_aimed := value == Edge.AIMED
		if is_aimed != (edge == Edge.AIMED):
			_swell(1.15 if is_aimed else 1.0)
		edge = value
		_edge_quad.visible = edge != Edge.NONE
		_edge_paint.albedo_color = EDGE_COLORS[edge]

var _body := Node3D.new()
var _swelling: Tween
var _lunging: Tween
var _edge_paint := _make_paint(GREEN)
var _edge_quad: MeshInstance3D
var _attack_label := _make_label(Vector2(-0.85, -1.38), 90, GOLD)
var _health_label := _make_label(Vector2(0.85, -1.38), 90, RED)


func _init(card_kind: String) -> void:
	kind = card_kind
	name = kind.capitalize()
	var data := Cards.ALL[kind]
	cost = data.cost
	attack = data.attack
	health = data.health
	add_child(_body)

	_add_quad(_make_paint(BACK), PI, 0.002)
	_add_quad(_make_paint(BACK_CENTRE), PI, 0.004, size - Vector2(0.4, 0.4))
	var art := _make_paint(Color.WHITE)
	art.albedo_texture = load("res://addons/card_3d/examples/battle/art/%s-card.svg" % kind)
	art.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_add_quad(art, 0.0, 0.004)
	_edge_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_edge_quad = _add_quad(_edge_paint, 0.0, 0.0, size + Vector2(0.2, 0.2))
	_edge_quad.visible = false

	var title := _make_label(Vector2(0.0, -0.42), 46, Color(0.13, 0.1, 0.08))
	title.text = name
	title.outline_size = 0
	_body.add_child(title)
	var text := _make_label(Vector2(0.0, -0.86), 38, Color(0.13, 0.1, 0.08))
	text.text = data.text
	text.outline_size = 0
	text.width = 430.0
	text.line_spacing = -6.0
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(text)
	if not is_spell():
		_body.add_child(_attack_label)
		_body.add_child(_health_label)
	if cost > 0:
		var cost_label := _make_label(Vector2(-0.95, 1.4), 100, BLUE)
		cost_label.text = str(cost)
		_body.add_child(cost_label)


## A spell does not use its number labels, so nothing else frees them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for label: Label3D in [_attack_label, _health_label]:
			if is_instance_valid(label) and not label.get_parent():
				label.free()


func is_spell() -> bool:
	return Cards.ALL[kind].health == 0


## Text that floats up from the card and fades away.
func float_text(text: String, color: Color) -> void:
	var label := _make_label(Vector2.ZERO, 200, color)
	label.text = text
	label.position.z = 0.8
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", 1.7, 0.9)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


func shake() -> void:
	if not is_inside_tree() or (_lunging and _lunging.is_running()):
		return
	var tween := _body.create_tween()
	for x: float in [0.25, -0.2, 0.12, 0.0]:
		tween.tween_property(_body, "position:x", x, 0.05)


## Leaves the visible card where it was picked up, while the library moves the card itself under the
## pointer. A spell almost disappears.
func start_aiming(from: Transform3D) -> void:
	_body.top_level = true
	_body.global_transform = from
	if is_spell():
		_swell(0.35)


## Puts the visible card back where the library has it.
func stop_aiming() -> void:
	if not _body.top_level:
		return
	_body.top_level = false
	_body.transform = Transform3D.IDENTITY
	if is_spell():
		_body.scale = Vector3.ONE * 0.35
		_swell(1.0)


func _swell(to: float) -> void:
	if _swelling:
		_swelling.kill()
	_swelling = _body.create_tween()
	_swelling.tween_property(_body, "scale", Vector3.ONE * to, 0.1)


## Jumps at a place in the world and back.
func lunge(at: Vector3, time: float) -> void:
	if time <= 0.0 or not is_inside_tree():
		return
	var goal := to_local(at) * 0.6
	goal.z = 1.0
	var tween := _body.create_tween().set_trans(Tween.TRANS_QUAD)
	_lunging = tween
	tween.tween_property(_body, "position", goal, time * 0.4).set_ease(Tween.EASE_IN)
	tween.tween_property(_body, "position", Vector3.ZERO, time * 0.6).set_ease(Tween.EASE_OUT)


func _add_quad(
	material: Material, angle: float, height: float, quad_size: Vector2 = size
) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = quad_size
	mesh.material = material
	var side := MeshInstance3D.new()
	side.mesh = mesh
	side.rotation.y = angle
	side.position = side.basis.z * height
	_body.add_child(side)
	return side


static func _make_paint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


static func _make_label(at: Vector2, font_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.position = Vector3(at.x, at.y, 0.006)
	label.font_size = font_size
	label.outline_size = 24
	label.modulate = color
	label.double_sided = false
	return label
