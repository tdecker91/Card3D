# Upgrading from Card3D 3.x

Card3D 4.0 is a rewrite, so a 3.x game needs its card code rewritten. Back up or commit your project first.

1. Delete `addons/card_3d/`, then install 4.0. Don't copy 4.0 over 3.x: old scripts left behind clash with the new ones. Expect
   errors from scripts that use 3.x classes.
2. Change your card scene's root to `CardNode3D`, or make cards in code as in the README.
3. Replace the `DragController` with a `CardTable3D` and each `CardCollection3D` with a `CardZone3D`, choosing a layout. Delete
   the drop zone collision shapes.
4. Move your `DragStrategy` code into `CardZoneRules`.
5. Connect to the new signals.

The examples in `addons/card_3d/examples/` include the 3.x solitaire and battle games, rebuilt.
