extends Node
## Saves pictures of the Pass the Pigs table (an online game mid-turn, the hog
## call window, the win screen) to the user data folder. Run with a window.
func _ready() -> void:
	var out := OS.get_user_data_dir()
	var g := PigsGame
	PigsNet.is_host = true
	g.is_host = true
	PigsNet.names = ["Alex", "Samantha Longname"]
	g.start_new_match(false)
	g.scores = [42, 67]
	g.turn_points = 15
	g.last_pig_1 = g.PigPos.RAZORBACK
	g.last_pig_2 = g.PigPos.TROTTER
	g.last_roll_title = "Mixed: Razorback + Trotter! (+10 pts)"
	g.last_event_type = "BANK"   # shows the result without the roll animation
	var table: Node = load(PigsNet.TABLE_SCENE).instantiate()
	add_child(table)
	await _snap(out.path_join("pigs_table.png"))
	g.current_turn = 1           # the other player's turn: hog call is offered
	g.state_updated.emit()
	await _snap(out.path_join("pigs_their_turn.png"))
	table.hog_call_modal.open_modal()
	await _snap(out.path_join("pigs_hog_call.png"))
	table.hog_call_modal.visible = false
	g.game_over = true
	g.winner_index = 1
	g.scores = [64, 103]
	g.state_updated.emit()
	await _snap(out.path_join("pigs_game_over.png"))
	get_tree().quit()

func _snap(path: String) -> void:
	for i in 12: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
