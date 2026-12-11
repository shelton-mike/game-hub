extends Node
## Headless end-to-end test for Sequence: run two copies, one with --role=host
## and one with --role=guest (add --server=<address> to use another machine).
## They sign up, meet in a room, open the real board screen and take turns by
## "tapping" a hand card and then a board space through the screen's own handlers.
## At the end each prints a fingerprint of its board; the two must match.
const MOVES_EACH := 12
var role := "host"
var me := 1
var board: Node

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.split("=")[1]
		if a.begins_with("--server="):
			Online.server_host = a.split("=")[1]
			Online._make_client()
	me = 1 if role == "host" else 2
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
	var err: String = await Online.register("seq%s%s@test.local" % [role, tag], "pw-12345678", "Seq%s%s" % [role.capitalize(), tag])
	say("register: '%s'" % err)
	var ready := [false]
	SeqNet.match_ready.connect(func(): ready[0] = true)
	var code_file := OS.get_user_data_dir().path_join("seq_code")
	if role == "host":
		Online.room_ready.connect(func(code):
			var f := FileAccess.open(code_file, FileAccess.WRITE); f.store_string(code); f.close())
		SeqNet.host_game()
	else:
		await wait_until(func(): return FileAccess.file_exists(code_file), 20)
		var code := FileAccess.get_file_as_string(code_file)
		say("joining code %s" % code)
		SeqNet.join_game(code)
	say("match_ready=%s" % await wait_until(func(): return ready[0], 20))

	board = load("res://games/sequence/GameBoard.tscn").instantiate()
	add_child(board)
	var dealt: bool = await wait_until(func(): return board.local_hand.size() == SeqGame.HAND_SIZE and not board.latest_chips.is_empty(), 10)
	say("board open, dealt=%s hand=%s" % [dealt, board.local_hand])

	var moves := 0
	var t := 0.0
	while moves < MOVES_EACH and t < 120.0 and SeqGame.match_active:
		if board.current_turn == me:
			var before := _fingerprint()
			_take_turn()
			moves += 1
			await wait_until(func(): return board.current_turn != me or not SeqGame.match_active, 8)
			if _fingerprint() == before and SeqGame.match_active:
				say("ERROR move %d changed nothing: %s" % [moves, board.status_label.text])
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	# Let the last sync arrive.
	await get_tree().create_timer(2.5).timeout
	say("panels: %s | %s | status: %s" % [board.player_panels[board.local_player_id].name.text,
		board.player_panels[3 - board.local_player_id].name.text, board.status_label.text])
	say("FINAL moves=%d turn=%d scores=%s chips_on_board=%d board=%s" % [moves, board.current_turn,
		SeqGame.scores, _count_chips(), _fingerprint()])
	if role == "host":
		DirAccess.remove_absolute(code_file)
	get_tree().quit()

## Pick a card and a space the way a player would, then tap them on the screen.
func _take_turn() -> void:
	var opp := 2 if me == 1 else 1
	for card in board.local_hand:
		for r in SeqGame.GRID_SIZE:
			for c in SeqGame.GRID_SIZE:
				var chip := int(board.latest_chips[r][c])
				var locked: bool = board.latest_locked.size() > r and bool(board.latest_locked[r][c])
				if board._is_valid_target(card, SeqGame.BOARD_LAYOUT[r][c], chip, opp, locked):
					say("play %s at %d,%d" % [card, r, c])
					board._on_hand_card_pressed(card)
					board._on_board_cell_pressed(r, c)
					return
	say("no playable card in %s" % [board.local_hand])

func _fingerprint() -> String:
	var flat := []
	for row in board.latest_chips:
		for v in row:
			flat.append(int(v))
	return str(hash(flat))

func _count_chips() -> int:
	var n := 0
	for row in board.latest_chips:
		for v in row:
			if int(v) == 1 or int(v) == 2: n += 1
	return n
