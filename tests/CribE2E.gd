extends Node
## Headless end-to-end test for Cribbage: run two copies, one with --role=host and
## one with --role=guest (add --server=<address> to use another machine). They
## sign up, meet in a room, open the real table and play a whole game to 121 with
## the computer player choosing every move, sent through CribNet. Each copy checks
## it never sees the other's hidden cards, and prints the final score, which must match.
var role := "host"
var me := 0
var dir := ""
var _last_key := ""
var leaks := 0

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
	var err: String = await Online.register("crib%s%s@test.local" % [role, tag], "pw-12345678", "Crib%s%s" % [role.capitalize(), tag])
	say("register: '%s' signed_in=%s" % [err, Online.is_signed_in()])
	var ready := [false]
	CribNet.match_ready.connect(func(): ready[0] = true)
	var code_file := dir.path_join("crib_code")
	if role == "host":
		Online.room_ready.connect(func(code):
			var f := FileAccess.open(code_file, FileAccess.WRITE); f.store_string(code); f.close())
		CribNet.host_game()
	else:
		await wait_until(func(): return FileAccess.file_exists(code_file), 20)
		var code := FileAccess.get_file_as_string(code_file)
		say("joining code %s" % code)
		CribNet.join_game(code)
	say("match_ready=%s" % await wait_until(func(): return ready[0], 20))
	var table: Node = load(CribNet.TABLE_SCENE).instantiate()
	add_child(table)
	var dealt: bool = await wait_until(func(): return CribGame.phase == CribGame.Phase.DISCARD and CribGame.hands[me].size() == 6, 10)
	say("dealt=%s names=%s dealer=%d" % [dealt, CribGame.names, CribGame.dealer])

	var t := 0.0
	var moves := 0
	var hands_seen := 0
	while t < 240.0 and CribGame.phase != CribGame.Phase.GAME_OVER:
		_check_hidden()
		if _act():
			moves += 1
		if CribGame.hand_no != hands_seen:
			hands_seen = CribGame.hand_no
			say("hand %d  scores %s" % [hands_seen, CribGame.scores])
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	await get_tree().create_timer(1.5).timeout
	say("FINAL phase=%d winner=%d scores=%s hands=%d my_moves=%d hidden_leaks=%d" % [
		CribGame.phase, CribGame.winner, CribGame.scores, CribGame.hand_no, moves, leaks])
	if role == "host":
		DirAccess.remove_absolute(code_file)
	get_tree().quit()

## The guest must never see the host's cards or the crib before the show.
func _check_hidden() -> void:
	if me != 1:
		return
	var g := CribGame
	if g.phase == g.Phase.SHOW or g.phase == g.Phase.GAME_OVER:
		return
	for c in g.hands[0] + g.kept[0] + g.crib:
		if c != -1:
			leaks += 1
			return

## One move, made by tapping the real table's controls, if it's ours to make.
func _act() -> bool:
	var g := CribGame
	var key := "%d|%d|%d|%d|%s|%s|%d" % [g.phase, g.hand_no, g.turn, g.count,
		g.hands[me].size(), g.discarded[me], int(g.ready_flags[me])]
	if key == _last_key:
		return false
	var table: Node = get_child(0)
	match g.phase:
		g.Phase.DISCARD:
			if g.discarded[me]: return false
			var two: Array = CribBot.choose_discard(g.hands[me], g.dealer == me)
			table.selected = two.duplicate()
			table._on_action()
		g.Phase.PEGGING:
			if g.turn != me: return false
			var c := CribBot.choose_play(g.hands[me], g.pile, g.count)
			if c < 0:
				say("ERROR my turn but nothing playable, count %d" % g.count)
				return false
			table._on_card(c)
		g.Phase.SHOW:
			if g.ready_flags[me]: return false
			table._send({"type": "READY"})
		_:
			return false
	_last_key = key
	return true
