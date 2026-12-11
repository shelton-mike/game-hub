extends Node
## Headless end-to-end test for Rook: run two copies, one with --role=host and
## one with --role=guest (add --server=<address> to use another machine).
## They sign up, meet in a room, and play one full round with simple bots:
## host bids 55, guest bids 60, host passes, so the guest wins the bid and
## sends its nest discards, trump and every card over the network.
var role := "host"
var me := 0
var dir := ""
var _last_key := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.split("=")[1]
		if a.begins_with("--server="):
			Online.server_host = a.split("=")[1]
			Online._make_client()
	me = 0 if role == "host" else 1
	dir = OS.get_user_data_dir()
	_run()

func say(m: String) -> void:
	print("[%s] %s" % [role, m])

func wait_until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while not cond.call():
		await get_tree().create_timer(0.1).timeout
		t += 0.1
		if t > secs: return false
	return true

func _run() -> void:
	var tag := str(randi() % 100000)
	var err: String = await Online.register("rook%s%s@test.local" % [role, tag], "pw-12345678", "Rook%s%s" % [role.capitalize(), tag])
	say("register: '%s' signed_in=%s" % [err, Online.is_signed_in()])
	var ready := [false]
	RookNet.match_ready.connect(func(): ready[0] = true)
	var code_file := dir.path_join("rook_code")
	if role == "host":
		Online.room_ready.connect(func(code):
			var f := FileAccess.open(code_file, FileAccess.WRITE); f.store_string(code); f.close())
		RookNet.host_game()
	else:
		await wait_until(func(): return FileAccess.file_exists(code_file), 20)
		var code := FileAccess.get_file_as_string(code_file)
		say("joining code %s" % code)
		RookNet.join_game(code)
	say("match_ready=%s" % await wait_until(func(): return ready[0], 20))
	var dealt: bool = await wait_until(func(): return RookGame.current_phase == RookGame.Phase.BIDDING and RookGame.hands[me].size() == 10, 10)
	say("dealt=%s my_hand=%d nest=%d is_host=%s names=%s" % [dealt, RookGame.hands[me].size(), RookGame.nest.size(), RookNet.is_host, RookNet.names])

	var t := 0.0
	var plays := 0
	while t < 150.0:
		var ph: int = RookGame.current_phase
		if ph == RookGame.Phase.ROUND_OVER or ph == RookGame.Phase.GAME_OVER:
			break
		if _act():
			plays += 1
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	await get_tree().create_timer(1.5).timeout
	var s: Dictionary = RookGame.last_round_summary
	say("FINAL phase=%d bidder=%d bid=%d trump=%s scores=%s round_pts=%s made=%s my_actions=%d" % [
		RookGame.current_phase, RookGame.high_bidder, RookGame.high_bid, RookGame.trump_suit,
		RookGame.scores, RookGame.round_points, s.get("made", "?"), plays])
	if role == "host":
		DirAccess.remove_absolute(code_file)
	get_tree().quit()

## Take one bot action if it's our move. Returns true if it acted.
func _act() -> bool:
	var g := RookGame
	# Everything that changes after any move, so the bot never acts twice on one position.
	var key := "%d|%d|%d|%d|%d|%s" % [g.current_phase, g.turn_peer, g.current_trick.size(),
		g.hands[0].size() + g.hands[1].size(), g.high_bid, JSON.stringify(g.batteries)]
	if key == _last_key:
		return false
	match g.current_phase:
		RookGame.Phase.BIDDING:
			if g.turn_peer != me: return false
			var bid := 0
			if me == 0 and g.high_bidder == -1: bid = 55
			elif me == 1 and g.high_bid < 60: bid = 60
			say("bid %d" % bid)
			g.submit_bid(me, bid)
		RookGame.Phase.NEST_EXCHANGE:
			if g.high_bidder != me: return false
			var ids := []
			for i in 4: ids.append(g.hands[me][i]["id"])
			say("nest discard %s (hand %d)" % [ids, g.hands[me].size()])
			g.discard_to_nest(me, ids)
		RookGame.Phase.TRUMP_SELECT:
			if g.high_bidder != me: return false
			var suit: String = g.hands[me][0]["suit"]
			say("trump %s" % suit)
			g.select_trump(me, suit)
		RookGame.Phase.PLAYING:
			if g.turn_peer != me or g.current_trick.size() >= 2: return false
			for i in g.hands[me].size():
				if g.can_play_card(me, g.hands[me][i]):
					g.play_card(me, "hand", i)
					_last_key = key
					return true
			for i in 5:
				var up = g.batteries[me][i]["up"]
				if up != null and g.can_play_card(me, up):
					g.play_card(me, "battery", i)
					_last_key = key
					return true
			say("ERROR no playable card")
			return false
		_:
			return false
	_last_key = key
	return true
