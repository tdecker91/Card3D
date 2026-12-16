# Upgrading from Card3D 3.x

Card3D 4.0 is a new library. It keeps the name and the folder, but the classes, scenes and signals are all different, so a 3.x
game needs its card code rewritten. The ideas map closely, and most games get shorter.

## Before you install

Both versions live in `addons/card_3d/`. **Delete the old folder first**, then install 4.0. Copying 4.0 over 3.x leaves old
scripts behind, and their class names clash.

Keep a copy of your project, or commit it, before you start. Scenes that use the 3.x classes will not open cleanly until they
are rebuilt.

## What replaces what

| 3.x | 4.0 |
| --- | --- |
| `DragController` | `CardTable3D`. Zones anywhere below it register themselves; `add_zone` for zones elsewhere |
| `CardCollection3D` | `CardZone3D` |
| `Card3D` (a scene to inherit) | `CardNode3D` (a node: put your meshes inside it, facing +Z) |
| `CardLayout`, `FanCardLayout`, `LineCardLayout`, `PileCardLayout` | `CardZoneLayout`, `CardFanLayout`, `CardRowLayout`, `CardPileLayout`, and `CardCascadeLayout` |
| `DragStrategy` | `CardZoneRules` |
| `dropzone_collision_shape`, `dropzone_z_offset`, collision layers | Nothing. Cards and zones are found by maths. Use `drop_size` and `drop_margin` to change a zone's drop area |
| `card_drag_plane` | `drag_height`: held cards float this far above the zone under them |

### Cards

| 3.x `Card3D` | 4.0 `CardNode3D` |
| --- | --- |
| `face_down` | `face_up` (the opposite) |
| `hover_scale_factor`, `hover_pos_move` | `hover_scale`, `hover_lift` |
| `move_tween_duration`, `rotate_tween_duration` | The zone's `settle_time` and `bounce` |
| `card_3d_mouse_down`, `card_3d_mouse_up` | `clicked(card)` |
| `card_3d_mouse_over`, `card_3d_mouse_exit` | `hover_changed(card, hovered)` |
| `animate_to_position`, `set_hovered`, `disable_collision` | Not needed: the card moves itself to its zone's place for it |

Set `size` if your cards are not 2.5 by 3.5.

### Zones

| 3.x `CardCollection3D` | 4.0 `CardZone3D` |
| --- | --- |
| `cards`, `card_indicies` | `get_card(index)`, `get_card_count()`, `get_card_index(card)`, `get_cards()` |
| `append_card`, `insert_card`, `prepend_card` | `add_card(card, index := -1)`, `add_cards(cards, index, stagger)`. A card in another zone moves from there |
| `pop_card`, `shift_card`, `remove_card(index)`, `remove_all` | `remove_cards(cards)`, `clear()` (frees them) |
| `move_card(card, index)` | `add_card(card, index)` on the zone it is already in, or `set_order(cards)` |
| `card_layout_strategy` | `layout` |
| `drag_strategy` | `rules` |
| `card_added`, `card_moved` | `cards_added(move)`, `cards_removed(move)`, `cards_reordered(move)` |
| `card_clicked` | `clicked(zone)` on the zone, or `clicked(card)` on the card |
| `card_selected`, `card_deselected`, `mouse_enter_drop_zone`, `mouse_exit_drop_zone` | `CardTable3D`'s `drag_started`, `drag_ended` and `drag_target_changed` |

### Rules

| 3.x `DragStrategy` | 4.0 `CardZoneRules` |
| --- | --- |
| `can_select`, `can_select_card` | `allow_drag`, `can_drag(card, zone)` |
| `can_remove`, `can_remove_card` | `can_release(move)`, asked of the zone the cards leave |
| `can_reorder`, `can_reorder_card` | `allow_reorder` |
| `can_insert`, `can_insert_card` | `allow_drop`, `can_accept(move)`, asked of the zone they land in |

`get_dragged_cards(card, zone)` picks up several cards together, `capacity` limits a zone, and `drop_mode` chooses whether drops
go in between, on the end or onto a card.

### Signals on the table

| 3.x `DragController` | 4.0 `CardTable3D` |
| --- | --- |
| `drag_started(card)`, `drag_stopped(card)` | `drag_started(cards)`, `drag_ended(cards)` |
| `card_moved(card, from_collection, to_collection, from_index, to_index)` | `cards_moved(move)`: `move.cards`, `from_zone`, `from_indices`, `to_zone`, `to_index` |
| | `drop_rejected(move)`, `cards_targeted(move)` |

## A suggested order

1. Delete `addons/card_3d/`, install 4.0, and open the project. Expect errors from scripts that use 3.x classes.
2. Change your card scene's root to `CardNode3D`, or make cards in code as in the README.
3. Replace the `DragController` with a `CardTable3D` and each `CardCollection3D` with a `CardZone3D`, choosing a layout. Delete
   the drop zone collision shapes.
4. Move your `DragStrategy` code into `CardZoneRules`.
5. Connect to the new signals.

The examples in `addons/card_3d/examples/` include the 3.x solitaire and battle games, rebuilt.
