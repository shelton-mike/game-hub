extends Node
## Sequence against the computer, on the real board. Player 1's moves are tapped
## on the board (chosen by the same move-scoring as the computer), the computer
## answers, and the game must reach two sequences. Run headless, or with a
## window to save seq_cpu.png to the user data folder. Add -- --games=N to play
## N games and print who won, and --random to make player 1 play any legal
## move (the computer should then win nearly every game).
var fails := 0

func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1

func _ready() -> void:
	var games := 1
	var random_p1 := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--games="): games = int(a.split("=")[1])
		if a == "--random": random_p1 = true    # player 1 plays any legal move
	var g := SeqGame
	g.bot_delay = 0.05
	var wins := {1: 0, 2: 0, 0: 0}
	for n in games:
		# Same as SeqNet.start_vs_computer(), but the board opens inside this test scene.
		SeqNet._reset(true)
		g.vs_bot = true
		SeqNet.names = {1: "You", 2: "Computer"}
		g.start_new_game()
		var board: Node = load(SeqNet.TABLE_SCENE).instantiate()
		add_child(board)
		await get_tree().process_frame
		if n == 0:
			check("no reconnect cover", not board.reconnect_overlay.visible)
			check("player panels say You and Computer", board.player_panels[1].name.text == "You" and board.player_panels[2].name.text == "Computer")
		var turns := 0
		var t := 0.0
		while g.match_active and t < 120.0 and turns < 300:
			if g.current_turn == 1:
				turns += 1
				for card in g.hands[1]:
					if g.is_dead_card(card) and not g.deck.is_empty():
						board._on_hand_card_pressed(card)
						board._on_swap_button_pressed()
						break
				var m := SeqBot.moves(1)
				if random_p1: m.shuffle()
				if m.is_empty():
					g.pass_turn(1)
				else:
					board._on_hand_card_pressed(m[0].card)
					board._on_board_cell_pressed(m[0].row, m[0].col)
			await get_tree().create_timer(0.02).timeout
			t += 0.02
		var winner := 0
		if g.scores[1] >= 2: winner = 1
		elif g.scores[2] >= 2: winner = 2
		wins[winner] += 1
		print("game %d: winner %s, sequences %s, %d turns each" % [n + 1, ["none", "you", "computer"][winner], g.scores, turns])
		if n == 0:
			await get_tree().process_frame
			check("game finished", winner != 0)
			check("winner shown: " + board.winner_label.text, board.game_over_overlay.visible)
			if DisplayServer.get_name() != "headless":
				board.game_over_overlay.visible = false
				for i in 5: await get_tree().process_frame
				var path := OS.get_user_data_dir().path_join("seq_cpu.png")
				get_viewport().get_texture().get_image().save_png(path)
				print("saved ", path)
		board.queue_free()
		await get_tree().process_frame
	if games > 1:
		print("player 1 won %d, computer won %d, unfinished %d" % [wins[1], wins[2], wins[0]])
		check("all games finished", wins[0] == 0)
	print("RESULT ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails > 0 else 0)
