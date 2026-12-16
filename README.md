# Card3D

A simple and handy library for managing 3D cards in Godot. Hands, piles and rows of cards, with drag and drop between them.
Look and feel inspired by Hearthstone.

It is built to fit any card game: the library handles the cards, layouts and dragging, and your game supplies the rules.

## Features

- **CardTable3D**: lets the player hover, click and drag the cards in every zone below it.
- **CardZone3D**: an ordered group of cards, such as a hand, a pile or a row.
  - layouts: fan, row, pile and cascade, or your own
  - rules for what can be dragged and dropped, and where drops go: in between, on the end, or onto a card
- **CardNode3D**: a single card. Put your own meshes inside it.
- Works from any camera angle, with mouse or touch.
- Editor support: zones preview their layout, warn about setup mistakes, and every class has built-in help (F1).

## Screenshots

![Solitaire](screenshots/solitaire.jpg)

![Battle](screenshots/battle.jpg)

![Playground](screenshots/playground.jpg)

## Installation

Import the asset from the Godot Asset Library into an existing project, or copy `addons/card_3d/` from this repository. There
is no plugin to enable. Requires Godot 4.5 or later.

Upgrading from 3.x? See [MIGRATION.md](MIGRATION.md).

## Usage

1. Add a `CardTable3D` to your scene.
2. Add one or more `CardZone3D` nodes below it, and pick a layout for each in the Inspector.
3. Make your cards: a `CardNode3D` with your meshes inside it, facing +Z.
4. Add cards to the zones from code with `add_card`.
5. Write your game's rules by extending `CardZoneRules`, and connect to the table's signals such as `cards_moved`.

A complete scene in one script: attach it to a `Node3D` and run it.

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

The examples in `addons/card_3d/examples/` show whole games: solitaire, a creature battle, an online card game, and a
playground to tune how cards feel. Open `menu.tscn` to try them.

## Acknowledgements

- Playing cards redrawn after [Kenney's Boardgame Pack](https://www.kenney.nl/assets/boardgame-pack). See
  [CREDITS](addons/card_3d/CREDITS.md).

## License

MIT, see [LICENSE](LICENSE).
