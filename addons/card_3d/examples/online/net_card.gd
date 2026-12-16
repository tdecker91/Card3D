extends CardNode3D
## A card that does not know what it is until the server says so.

const SUITS: PackedStringArray = ["clubs", "diamonds", "hearts", "spades"]
const RANKS: PackedStringArray = [
	"A", "02", "03", "04", "05", "06", "07", "08", "09", "10", "J", "Q", "K"
]
const NAMES: PackedStringArray = [
	"ace", "2", "3", "4", "5", "6", "7", "8", "9", "10", "jack", "queen", "king"
]
const UNKNOWN := -1

## From 0 to 51, or [constant UNKNOWN].
var id := UNKNOWN
## Greyed out while the server has not answered.
var is_asking := false:
	set(value):
		is_asking = value
		_front.albedo_color = Color(0.62, 0.68, 0.8) if value else Color.WHITE

var _front := _make_paint("card_back")


func _init(card_id: int = UNKNOWN) -> void:
	name = "Card"
	face_up = false
	_add_side(_front, 0.0)
	_add_side(_make_paint("card_back"), PI)
	if card_id != UNKNOWN:
		reveal(card_id)


## Shows its face to the player.
func reveal(card_id: int) -> void:
	id = card_id
	_front.albedo_texture = _load_picture("card_%s_%s" % [SUITS[id / 13], RANKS[id % 13]])
	face_up = true


func _add_side(paint: Material, angle: float) -> void:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = paint
	var side := MeshInstance3D.new()
	side.mesh = mesh
	side.rotation.y = angle
	side.position = side.basis.z * 0.002
	add_child(side)


static func _make_paint(picture: String) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = _load_picture(picture)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	paint.roughness = 0.9
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return paint


static func _load_picture(picture: String) -> Texture2D:
	return load("res://addons/card_3d/examples/cards/%s.svg" % picture)
