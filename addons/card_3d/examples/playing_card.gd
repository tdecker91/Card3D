extends CardNode3D
## A playing card for the demo: two pictures, back to back.

const SUITS: PackedStringArray = ["clubs", "diamonds", "hearts", "spades"]
const RANKS: PackedStringArray = [
	"A", "02", "03", "04", "05", "06", "07", "08", "09", "10", "J", "Q", "K"
]

var rank: int  # 1 is the ace, 13 the king
var suit: int


func _init(card_suit: int, card_rank: int) -> void:
	suit = card_suit
	rank = card_rank
	name = "%s %s" % [SUITS[suit], RANKS[rank - 1]]
	_add_side("card_%s_%s" % [SUITS[suit], RANKS[rank - 1]], 0.0)
	_add_side("card_back", PI)


func is_red() -> bool:
	return suit == 1 or suit == 2


func _add_side(picture: String, angle: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://addons/card_3d/examples/cards/%s.svg" % picture)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.roughness = 0.9
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = material
	var side := MeshInstance3D.new()
	side.mesh = mesh
	side.rotation.y = angle
	side.position = side.basis.z * 0.002
	add_child(side)
