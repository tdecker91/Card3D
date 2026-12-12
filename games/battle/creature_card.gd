extends CardNode3D
## A creature with live numbers on it. The picture is an image and the numbers are 3D labels.

const PAPER := Color(0.93, 0.87, 0.74)
const BACK := Color(0.2, 0.22, 0.42)
const BACK_CENTRE := Color(0.3, 0.33, 0.6)
const READY := Color(0.35, 1.0, 0.4)

var creature: String
var attack: int:
	set(value):
		attack = value
		_attack_label.text = str(value)
var health: int:
	set(value):
		health = value
		_health_label.text = str(maxi(value, 0))
## Shown by a green edge.
var can_attack := false:
	set(value):
		can_attack = value
		_ready_edge.visible = value

var _ready_edge: MeshInstance3D
var _attack_label := _make_label(Vector2(-0.8, -1.3), 110, Color(0.95, 0.75, 0.2))
var _health_label := _make_label(Vector2(0.8, -1.3), 110, Color(0.9, 0.25, 0.2))


func _init(creature_name: String, start_attack: int, start_health: int) -> void:
	creature = creature_name
	name = creature_name.capitalize()
	attack = start_attack
	health = start_health
	_add_quad(_make_paint(PAPER), 0.0, 0.002)
	_add_quad(_make_paint(BACK), PI, 0.002)
	_add_quad(_make_paint(BACK_CENTRE), PI, 0.004, size - Vector2(0.4, 0.4))
	var glow := _make_paint(READY)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ready_edge = _add_quad(glow, 0.0, 0.0, size + Vector2(0.2, 0.2))
	_ready_edge.visible = false

	var art := StandardMaterial3D.new()
	art.albedo_texture = load("res://games/battle/art/%s-card.svg" % creature)
	art.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_add_quad(art, 0.0, 0.004)
	var title := _make_label(Vector2(0.0, -0.45), 60, Color(0.2, 0.15, 0.1))
	title.text = name
	title.outline_size = 0
	for label: Label3D in [title, _attack_label, _health_label]:
		add_child(label)


## A number that floats up from the card and fades away.
func show_damage(amount: int) -> void:
	var label := _make_label(Vector2.ZERO, 220, Color(1.0, 0.3, 0.2))
	label.text = "-%d" % amount
	label.position.z = 0.6
	label.no_depth_test = true
	add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", 1.6, 0.9)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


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
	add_child(side)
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
