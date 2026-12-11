extends Node
## Pass the Pigs against the computer, on the real table. A simple player taps
## Roll / Pass (bank at 20), makes one hog call during the computer's turn (the
## computer must wait while the hog call window is open), and plays to 100.
## Run headless:  godot --headless res://tests/PigsCpuTest.tscn
## Run with a window to also save pigs_cpu.png to the user data folder.
var fails := 0

func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1

func _ready() -> void:
	var g := PigsGame
	g.bot_delay = 0.15
	g.bot_first_delay = 0.25
	# Same as PigsNet.start_vs_computer(), but the table opens inside this test
	# scene instead of replacing it.
	g.start_new_match(false, true)
	var table: Node = load(PigsNet.TABLE_SCENE).instantiate()
	add_child(table)
	await get_tree().process_frame
	await get_tree().process_frame
	check("table open", table != null and table.has_method("_refresh_ui"))
	check("vs computer mode", g.vs_bot and not g.local_pass_and_play)
	check("panels say You and Computer", table.player_panels[0].name.text == "You" and table.player_panels[1].name.text == "Computer")

	var hog_tested := false
	var bot_turns := 0
	var t := 0.0
	var was_bot := false
	while not g.game_over and t < 120.0:
		if g.current_turn == 1 and not was_bot:
			bot_turns += 1
		was_bot = g.current_turn == 1
		if g.current_turn == 0:
			if g.turn_points >= 20:
				table._on_pass_pressed()
			else:
				table._on_roll_pressed()
		elif not hog_tested and g.can_hog_call():
			# Open the hog call window: the computer must not throw while it's open.
			table.hog_call_modal.open_modal()
			var before := [g.last_pig_1, g.last_pig_2, g.turn_points, g.last_roll_title]
			await get_tree().create_timer(1.0).timeout
			check("computer waits while hog call window is open",
				before == [g.last_pig_1, g.last_pig_2, g.turn_points, g.last_roll_title])
			table.hog_call_modal._submit_call(g.PigPos.RAZORBACK, g.PigPos.SIDE_NO_DOT)
			check("hog call placed", g.hog_caller == 0)
			hog_tested = true
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	check("game finished (%d-%d, winner %s)" % [g.scores[0], g.scores[1], g.player_name(g.winner_index)], g.game_over)
	check("computer took turns (%d)" % bot_turns, bot_turns > 2)
	print("hog call tested: ", hog_tested)
	await get_tree().create_timer(1.5).timeout   # let the last throw's animation finish
	check("winner shown: " + table.winner_label.text.replace("\n", " / "), table.game_over_overlay.visible)
	if DisplayServer.get_name() != "headless":
		var path := OS.get_user_data_dir().path_join("pigs_cpu.png")
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)

	# Strategy spot checks.
	check("banks 20 at even score", PigsGame.bot_should_bank(30, 30, 20))
	check("keeps rolling at 12", not PigsGame.bot_should_bank(30, 30, 12))
	check("pushes on when opponent is at 85", not PigsGame.bot_should_bank(40, 85, 25))
	print("RESULT ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails > 0 else 0)
