# Card3D

Cards on a 3D table for Godot 4: hands, piles, rows and columns, with drag and drop. You write the rules of your game; Card3D
moves the cards, lays them out and lets the player pick them up.

![The examples](screenshots/examples.jpg)

- Cards spring into place, lean as they are dragged, turn over, and grow under the mouse.
- Zones lay cards out as a fan, a row, a pile or a cascade, or any way you write.
- Rules decide what may be picked up and where it may go, and can depend on anything in your game.
- A drop can go in between cards, on the end, or onto a card, as an attack or a spell.
- Mouse and touch. Works from code alone, for AI players, servers and undo.
- Godot 4.5 or later. GDScript only, nothing to enable.

## Install

From the Godot Asset Library: search for Card3D in the editor's AssetLib tab and download it. Or copy `addons/card_3d/` from
this repository into your project.

There is no plugin to enable. Upgrading from Card3D 3.x? Read [MIGRATION.md](MIGRATION.md) first: 4.0 is a new library.

## Your first table

Make a new scene with a `Node3D` root, attach this script to it, and run the scene. Drag the cards from the hand to the pile and
back, or reorder the hand.

```gdscript
extends Node3D


func _ready() -> void:
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 14)
	add_child(camera)
	add_child(DirectionalLight3D.new())

	# The table lets the player use every zone below it
	var table := CardTable3D.new()
	add_child(table)

	var hand := CardZone3D.new()
	hand.name = "Hand"
	hand.layout = CardFanLayout.new()
	hand.position = Vector3(0, -3, 0)
	table.add_child(hand)

	var pile := CardZone3D.new()
	pile.name = "Pile"
	pile.layout = CardPileLayout.new()
	pile.position = Vector3(0, 3, 0)
	table.add_child(pile)

	for i in 5:
		hand.add_card(make_card(str(i + 1)))

	table.cards_moved.connect(
		func(move: CardMove): print("%s went to the %s" % [move.cards[0].name, move.to_zone.name])
	)


## A card is any Node3D content inside a CardNode3D, facing +Z. Here: a coloured card with a number.
func make_card(text: String) -> CardNode3D:
	var card := CardNode3D.new()
	card.name = text
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.from_hsv(randf(), 0.35, 1.0)
	var quad := QuadMesh.new()
	quad.size = card.size
	quad.material = paint
	var face := MeshInstance3D.new()
	face.mesh = quad
	card.add_child(face)
	var label := Label3D.new()
	label.text = text
	label.font_size = 160
	label.modulate = Color.BLACK
	label.position.z = 0.01
	card.add_child(label)
	return card
```

The same works in the editor: add a `CardTable3D`, put `CardZone3D` nodes under it, and pick a layout in the Inspector. A zone
shows where its cards will sit while you place it.

## How it fits together

| Class | What it is |
| --- | --- |
| `CardTable3D` | Lets the player hover, click and drag the cards in every zone below it. Reports drags and drops. |
| `CardZone3D` | An ordered group of cards: a hand, a pile, a row or a single slot. Owns the order of its cards. |
| `CardNode3D` | A card. Put your meshes inside it. It moves itself to wherever its zone wants it. |
| `CardZoneLayout` | Where a zone's cards sit: `CardFanLayout`, `CardRowLayout`, `CardPileLayout`, `CardCascadeLayout`, or your own. |
| `CardZoneRules` | What the player may do with a zone's cards. Settings for simple cases, methods to override for your game. |
| `CardMove` | A record of cards changing place: which cards, from where, to where. Can be undone. |

Every class has help in the editor: press F1 and search for its name.

### Moving cards from code

```gdscript
pile.add_card(card)                  # to the top of the pile, from wherever it is
hand.add_cards(cards, 0, 0.1)        # to the front of the hand, one every 0.1 seconds
discard.remove_cards([card])         # out of play; free it or add it somewhere else
hand.set_order(sorted_cards)         # sort or shuffle
var top := pile.get_card(-1)         # read with get_card, get_card_count, get_card_index, get_cards
```

Code is never held to the rules. Each change is made at once and reported with the zone's `cards_added`, `cards_removed` and
`cards_reordered` signals, which carry a `CardMove`.

### Rules

Extend `CardZoneRules` and set it as a zone's `rules`. This is a solitaire column:

```gdscript
extends CardZoneRules


# Take a card and everything on top of it
func get_dragged_cards(card: CardNode3D, zone: CardZone3D) -> Array[CardNode3D]:
	return zone.get_cards().slice(zone.get_card_index(card))


# Build down in alternating colours. MyCard is your card script, with a rank and is_red().
func can_accept(move: CardMove) -> bool:
	if move.to_zone.get_card_count() == 0:
		return true
	var below: MyCard = move.to_zone.get_card(-1)
	var first: MyCard = move.cards[0]
	return first.rank == below.rank - 1 and first.is_red() != below.is_red()
```

The rules are asked while the player drags, so the zone only opens a gap where the cards may go.

`drop_mode` chooses where dropped cards go: `INSERT` in between the others, `END` always on the end, or `TARGET` onto the card
under the pointer. A `TARGET` drop moves nothing: the table emits `cards_targeted`, with the card in `move.target_card`, and the
held cards go back. Override `get_drop_mode(move)` when it depends on the cards, such as a board that takes creatures and lets
spells aim at them.

### Taking a move back

A drop is made as soon as the player lets go. If your game refuses it later, for example when a server says no, call
`move.undo()` and the cards fly back.

### Without a mouse

`table.highlight(card)`, `table.pick_up(card)`, then `table.drop_on(zone)` or `table.drop_on_card(card)`. They follow the
same rules and signals as the mouse, for gamepads and keyboards.

## Examples

Open `addons/card_3d/examples/menu.tscn` and run it (F6).

- **Solitaire:** Klondike with undo and two camera views.
- **Battle:** a creature battle seen from above. Drag creatures onto the board, and onto enemies to attack.
- **Online:** a card game where a pretend server decides, with delay and refusals you can turn up.
- **Playground:** a table with a slider for every setting, to see how cards feel. "Copy changes" copies your values.

They are there to read. Delete the `examples` folder when you no longer need it; the library does not use it.

## Licence

MIT, in [LICENSE](LICENSE). The example art is credited in [addons/card_3d/CREDITS.md](addons/card_3d/CREDITS.md).
