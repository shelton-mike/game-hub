extends Node
## Rook against the computer, on the real table. Player 1's moves are tapped on
## the table (chosen by the same rules as the computer, or at random with
## --random), the computer answers, and the match must reach 200.
## Run headless, or with a window to save rook_cpu.png to the user data folder.
## Add -- --games=N to play N matches and print who won.
var fails := 0
var random_p1 := false

func check(what: String, ok: bool) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1

func _ready() -> void:
	var games := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--games="): games = int(a.split("=")[1])
		if a == "--random": random_p1 = true
	var g := RookGame
	g.bot_delay = 0.03
	g.trick_pause = 0.03
	var wins := [0, 0]
	var unfinished := 0
	var bids_won := [0, 0]
	var bids_made := [0, 0]
	for n in games:
		# Same as RookNet.start_vs_computer(), but the table opens inside this test scene.
		RookNet._reset(true)
		g.vs_bot = true
		RookNet.names = ["You", "Computer"]
		g.start_new_match(true)
		var table: Node = load(RookNet.TABLE_SCENE).instantiate()
		add_child(table)
		await get_tree().process_frame
		await get_tree().process_frame
		if n == 0:
			check("panels say You and Computer", table.player_panels[0].name.text == "You" and table.player_panels[1].name.text == "Computer")
		var rounds := 0
		var last_key := ""
		var t := 0.0
		var shot_taken := false
		while g.current_phase != g.Phase.GAME_OVER and t < 240.0:
			var key := "%d|%d|%d|%d|%d|%d" % [g.current_phase, g.turn_peer, g.current_trick.size(),
				_cards_left(), g.high_bid, g.high_bidder]
			if key != last_key:
				if _act(table):
					last_key = key
			if g.current_phase == g.Phase.ROUND_OVER:
				var s: Dictionary = g.last_round_summary
				rounds += 1
				bids_won[int(s.bidder)] += 1
				if s.made: bids_made[int(s.bidder)] += 1
				table._on_next_round_pressed()
				last_key = ""
			if n == 0 and not shot_taken and g.current_phase == g.Phase.PLAYING and g.turn_peer == 0 \
					and g.current_trick.size() == 1 and DisplayServer.get_name() != "headless":
				shot_taken = true
				await get_tree().create_timer(0.3).timeout
				var path := OS.get_user_data_dir().path_join("rook_cpu.png")
				get_viewport().get_texture().get_image().save_png(path)
				print("saved ", path)
			await get_tree().create_timer(0.02).timeout
			t += 0.02
		if g.current_phase == g.Phase.GAME_OVER:
			rounds += 1
			var w := 0 if g.scores[0] >= g.scores[1] else 1
			wins[w] += 1
			print("match %d: %s won %d-%d in %d rounds" % [n + 1, ["you", "computer"][w], g.scores[0], g.scores[1], rounds])
		else:
			unfinished += 1
			print("match %d: UNFINISHED phase=%d scores=%s" % [n + 1, g.current_phase, g.scores])
		if n == 0:
			await get_tree().process_frame
			check("match finished", g.current_phase == g.Phase.GAME_OVER)
			check("end message: " + table.status_label.text, table.status_label.text.contains("wins") or table.status_label.text.contains("win the match"))
		table.queue_free()
		await get_tree().process_frame
	print("you won %d, computer won %d, unfinished %d; bids taken you %d / computer %d, made you %d / computer %d" % [
		wins[0], wins[1], unfinished, bids_won[0], bids_won[1], bids_made[0], bids_made[1]])
	check("all matches finished", unfinished == 0)
	print("RESULT ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails > 0 else 0)

## Player 1's move, made through the table's own controls. True if it acted.
func _act(table: Node) -> bool:
	var g := RookGame
	match g.current_phase:
		g.Phase.BIDDING:
			if g.turn_peer != 0: return false
			var bid := RookBot.choose_bid(0)
			if random_p1:
				bid = 0 if randf() < 0.5 or g.high_bid + 5 > 100 else maxi(50, g.high_bid + 5)
			table._on_bid_pressed(bid)
		g.Phase.NEST_EXCHANGE:
			if g.high_bidder != 0: return false
			var ids: Array = RookBot.choose_nest_discards(0)
			if random_p1:
				var h: Array = g.hands[0].duplicate()
				h.shuffle()
				ids = [h[0].id, h[1].id, h[2].id, h[3].id]
			table.selected_nest_ids.assign(ids)
			table._on_confirm_nest_pressed()
		g.Phase.TRUMP_SELECT:
			if g.high_bidder != 0: return false
			table._on_trump_pressed(g.SUITS.pick_random() if random_p1 else RookBot.choose_trump(0))
		g.Phase.PLAYING:
			if g.turn_peer != 0 or g.current_trick.size() >= 2: return false
			var pl: Dictionary = RookBot.choose_play(0)
			if random_p1:
				pl = RookBot.legal_plays(0).pick_random()
			if pl.is_empty():
				print("ERROR no legal play")
				return false
			if pl.source == "hand":
				table._on_hand_card_pressed(pl.index)
			else:
				table._on_battery_card_pressed(pl.index)
		_:
			return false
	return true

## Every card still out (hands plus both sides of the batteries): drops by one with each play.
func _cards_left() -> int:
	var n: int = RookGame.hands[0].size() + RookGame.hands[1].size()
	for p in 2:
		for slot in RookGame.batteries[p]:
			if slot["up"] != null: n += 1
			if slot["down"] != null: n += 1
	return n