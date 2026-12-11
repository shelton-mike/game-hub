extends Node
## Renders the Rook table (bidding, then playing) and the hub's Room screen
## afterwards, to the user data folder, to check layout and the screen-size switch.
## Run with a window (not --headless) so there is something to capture.
func _ready() -> void:
	var out := OS.get_user_data_dir()
	RookNet.is_host = true
	RookGame.is_host = true
	RookNet.names = ["Alex", "Samantha Longname"]
	RookGame.start_new_round()
	var table: Node = load("res://games/rook/GameTable.tscn").instantiate()
	add_child(table)
	await _snap(out.path_join("rook_bidding.png"))
	RookGame.trump_suit = "RED"
	RookGame.high_bidder = 0
	RookGame.high_bid = 70
	RookGame.current_phase = RookGame.Phase.PLAYING
	RookGame.turn_peer = 0
	RookGame.current_trick = [{"peer": 1, "card": {"suit": "GREEN", "rank": 10, "id": "GREEN_10"}, "source": "hand", "slot": 0}]
	RookGame.round_points = [25, 10]
	RookGame.state_updated.emit()
	await _snap(out.path_join("rook_playing.png"))
	RookGame.current_phase = RookGame.Phase.ROUND_OVER
	RookGame.current_trick = []
	RookGame.last_round_summary = {"bidder": 1, "bid": 70, "round_pts": [65, 35], "made": false}
	RookGame.state_updated.emit()
	await _snap(out.path_join("rook_round_over.png"))
	table.queue_free()
	await get_tree().process_frame
	Hub.current_game = Games.find("rook")
	add_child(load("res://hub/Room.tscn").instantiate())
	await _snap(out.path_join("rook_room.png"))
	print("size after table closed: ", get_tree().root.content_scale_size)
	get_tree().quit()

func _snap(path: String) -> void:
	for i in 10: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
