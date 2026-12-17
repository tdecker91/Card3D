extends Button
## Opens another scene: the games from the menu, and the menu from the games.

@export_file("*.tscn") var scene := "res://addons/card_3d/examples/menu.tscn"


func _pressed() -> void:
	get_tree().change_scene_to_file(scene)
