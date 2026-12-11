extends Node
## Renders the Sequence board (with a card selected) to the user data folder,
## to check the layout and hand card size. Run with a window, not --headless.
func _ready() -> void:
	SeqNet.is_host = true
	SeqNet.is_connected = true   # hide the "reconnecting" cover for the picture
	SeqNet.names = {1: "Alex", 2: "Samantha Longname"}
	SeqGame.start_new_game()
	var board: Node = load("res://games/sequence/GameBoard.tscn").instantiate()
	add_child(board)
	for i in 10: await get_tree().process_frame
	board._on_hand_card_pressed(board.local_hand[0])
	for i in 10: await get_tree().process_frame
	var path := OS.get_user_data_dir().path_join("sequence_board.png")
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
	get_tree().quit()
