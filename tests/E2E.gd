extends Node
## Headless end-to-end test: run two copies, one with --role=host and one with
## --role=guest. They sign up, meet in a room via its code and play turns.
var role := "host"
var quick := false
var log_path := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="): role = a.split("=")[1]
		if a == "--quick": quick = true
		if a.begins_with("--server="):
			# Test against another machine without touching the app's saved setting.
			Online.server_host = a.split("=")[1]
			Online._make_client()
	log_path = OS.get_user_data_dir().path_join("hub_%s.log" % role)
	_run()

func say(m: String) -> void:
	print("[%s] %s" % [role, m])
	var f := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
	f.seek_end(); f.store_line(m); f.close()

func wait_until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while not cond.call():
		await get_tree().create_timer(0.1).timeout
		t += 0.1
		if t > secs: return false
	return true

func _run() -> void:
	var tag := str(randi() % 100000)
	var err: String = await Online.register("%s%s@test.local" % [role, tag], "pw-12345678", "%s%s" % [role.capitalize(), tag])
	say("register: '%s' signed_in=%s user=%s" % [err, Online.is_signed_in(), Online.username()])
	var ready := [false]
	PigsNet.match_ready.connect(func(): ready[0] = true)
	PigsNet.connection_status_changed.connect(func(t, c): say("status: %s" % t))
	if quick:
		PigsNet.quick_match()
	elif role == "host":
		Online.room_ready.connect(func(code):
			var f := FileAccess.open(OS.get_user_data_dir().path_join("hub_code"), FileAccess.WRITE); f.store_string(code); f.close())
		PigsNet.host_game()
	else:
		await wait_until(func(): return FileAccess.file_exists(OS.get_user_data_dir().path_join("hub_code")), 20)
		var bad: String = await Online.join_room("pigs", "ZZZZ")
		say("join wrong code -> '%s'" % bad)
		var code := FileAccess.get_file_as_string(OS.get_user_data_dir().path_join("hub_code"))
		say("joining code %s" % code)
		PigsNet.join_game(code)
	say("match_ready=%s" % await wait_until(func(): return ready[0], 20))
	await get_tree().create_timer(1.5).timeout
	say("is_host=%s my_index=%d turn=%d" % [PigsNet.is_host, PigsGame.get_local_player_index(), PigsGame.current_turn])
	var my_turns := 0
	var t := 0.0
	while my_turns < 3 and t < 40.0:
		if PigsGame.is_my_turn():
			PigsGame.request_roll()
			await get_tree().create_timer(0.8).timeout
			say("rolled: %s (pot %d)" % [PigsGame.last_roll_title, PigsGame.turn_points])
			if PigsGame.is_my_turn() and PigsGame.turn_points > 0:
				PigsGame.request_pass()
				await get_tree().create_timer(0.8).timeout
			my_turns += 1
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	await get_tree().create_timer(3.0).timeout
	say("FINAL scores=%s turn=%d pot=%d last='%s'" % [PigsGame.scores, PigsGame.current_turn, PigsGame.turn_points, PigsGame.last_roll_title])
	# saved-account sign-in without a password
	var uid := Online.user_id()
	await Online.sign_out()
	var e2: String = await Online.sign_in_saved(uid)
	say("saved sign-in: '%s' user=%s accounts_on_device=%d" % [e2, Online.username(), Online.saved_accounts().size()])
	get_tree().quit()
