extends Node
## App-wide state for the hub screens.

var current_game: Dictionary = {}

func open_game(id: String) -> void:
	current_game = Games.find(id)
	get_tree().change_scene_to_file("res://hub/Room.tscn")

func net() -> Node:
	if current_game.is_empty() or current_game.net == "":
		return null
	return get_node("/root/" + current_game.net)

func to_picker() -> void:
	get_tree().change_scene_to_file("res://hub/GamePicker.tscn")

func to_login() -> void:
	get_tree().change_scene_to_file("res://hub/Login.tscn")
