# Changelog

## 4.0.0

A new library under the same name. Nothing from 3.x carries over unchanged: read [MIGRATION.md](MIGRATION.md) before
upgrading.

- `CardTable3D`, `CardZone3D`, `CardNode3D`, `CardZoneLayout`, `CardZoneRules` and `CardMove` replace `DragController`,
  `CardCollection3D`, `Card3D`, `CardLayout` and `DragStrategy`.
- Cards land where they are dropped, in zones turned any way and anywhere in the scene. Every drag ends cleanly, whatever
  frees or moves cards during it.
- Cards are found by maths, not by physics. No collision shapes, layers or drop zone offsets to set up.
- Springs instead of tweens: cards lean as they are dragged and settle with a bounce, and every amount is a setting.
- Layouts: fan, row, pile and cascade, or your own by writing one method. A zone shows its layout in the editor.
- Rules: settings for simple games, methods to override for yours, asked while the player drags. Drops go in between, on the
  end, or onto a card.
- Several cards dragged together, as in solitaire.
- Touch, and play from code with `highlight`, `pick_up`, `drop_on` and `drop_on_card`.
- `CardMove.undo()` takes back a drop that a server, or the game, refuses.
- Examples: solitaire, a creature battle, an online card game with a pretend server, and a playground with a slider for every
  setting. The playing cards are redrawn as vectors, and every picture has a clear licence.
- Godot 4.5 or later.
