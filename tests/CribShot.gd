extends Node
## Saves pictures of the cribbage table against the computer (discard, pegging,
## the show) to the user data folder. Run with a window, not --headless.
var table: Node

func _ready() -> void:
	seed(7)
	CribNet._reset(true)
	CribGame.vs_bot = true
	CribGame.names = ["You", "Computer"]
	CribGame.start_new_match()
	table = load("res://games/cribbage/Table.tscn").instantiate()
	add_child(table)
	await _frames(10)
	var h: Array = CribGame.hands[0]
	table._on_card(h[0])
	table._on_card(h[3])
	await _shot("crib_discard.png")
	table._on_action()
	# Play until a few cards are on the table.
	var t := 0.0
	while CribGame.pile.size() < 3 and t < 20.0:
		if CribGame.phase == CribGame.Phase.PEGGING and CribGame.turn == 0:
			CribGame.play(0, CribBot.choose_play(CribGame.hands[0], CribGame.pile, CribGame.count))
		await get_tree().create_timer(0.3).timeout
		t += 0.3
	await _shot("crib_pegging.png")
	t = 0.0
	while CribGame.phase == CribGame.Phase.PEGGING and t < 30.0:
		if CribGame.turn == 0:
			CribGame.play(0, CribBot.choose_play(CribGame.hands[0], CribGame.pile, CribGame.count))
		await get_tree().create_timer(0.3).timeout
		t += 0.3
	await _shot("crib_show.png")
	get_tree().quit()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(file: String) -> void:
	await _frames(8)
	var path := OS.get_user_data_dir().path_join(file)
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
