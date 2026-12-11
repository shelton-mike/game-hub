extends Node
## Internet play + player accounts for the Game Hub, built on a Nakama server.
##
## It deliberately mirrors the NearbyBridge plugin the games were written for
## (peer_connected / peer_disconnected / payload_received / connection_error,
## sendJson / startAdvertising / startDiscovery / stopAll), so a game's
## network script only needs to swap `nearby` for `Online` and use room codes.

signal peer_connected(endpoint_id: String, status: String)
signal peer_disconnected(endpoint_id: String)
signal payload_received(json_text: String)
signal connection_error(error_msg: String)
signal status_changed(text: String)
signal room_ready(code: String)
signal signed_in_changed

const OP_GAME := 1
const ACCOUNTS_FILE := "user://accounts.cfg"
const SETTINGS_FILE := "user://settings.cfg"
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" # no 0/O/1/I

var client: NakamaClient
var session: NakamaSession
var socket: NakamaSocket

var server_host := ServerConfig.DEFAULT_HOST
var game_id := ""        # which game the current room belongs to
var room_code := ""      # set for code rooms; empty for quick-match rooms
var match_id := ""
var is_host := false
var peers := {}          # session_id -> username

var _ticket := ""
var _searching_game := ""
var _reconnecting := false

func _ready() -> void:
	var s := ConfigFile.new()
	if s.load(SETTINGS_FILE) == OK:
		server_host = str(s.get_value("server", "host", ServerConfig.DEFAULT_HOST))
	_make_client()

func _make_client() -> void:
	client = Nakama.create_client(ServerConfig.SERVER_KEY, server_host, ServerConfig.PORT,
			ServerConfig.SCHEME, ServerConfig.TIMEOUT, NakamaLogger.LOG_LEVEL.ERROR)

func set_server_host(host: String) -> void:
	host = host.strip_edges()
	if host == "" or host == server_host:
		return
	server_host = host
	var s := ConfigFile.new()
	s.load(SETTINGS_FILE)
	s.set_value("server", "host", host)
	s.save(SETTINGS_FILE)
	_make_client()

# ---------------------------------------------------------------- accounts

func is_signed_in() -> bool:
	return session != null and socket != null and socket.is_connected_to_host()

func username() -> String:
	return session.username if session else ""

func user_id() -> String:
	return session.user_id if session else ""

## Accounts that have signed in on this device, most recent first.
## Each entry: {user_id, username, email}
func saved_accounts() -> Array:
	var cfg := ConfigFile.new()
	var out: Array = []
	if cfg.load(ACCOUNTS_FILE) != OK:
		return out
	for uid in cfg.get_sections():
		out.append({
			"user_id": uid,
			"username": cfg.get_value(uid, "username", "?"),
			"email": cfg.get_value(uid, "email", ""),
			"last_used": int(cfg.get_value(uid, "last_used", 0)),
		})
	out.sort_custom(func(a, b): return a.last_used > b.last_used)
	return out

func forget_account(uid: String) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_FILE) == OK and cfg.has_section(uid):
		cfg.erase_section(uid)
		cfg.save(ACCOUNTS_FILE)

## Create a new account. Returns "" on success or an error message.
func register(email: String, password: String, name: String) -> String:
	name = name.strip_edges()
	if name.length() < 2:
		return "Pick a player name of at least 2 characters."
	if password.length() < 8:
		return "Password must be at least 8 characters."
	var s: NakamaSession = await client.authenticate_email_async(email.strip_edges(), password, name, true)
	return await _finish_sign_in(s, email)

## Sign in to an existing account. Returns "" on success or an error message.
func sign_in(email: String, password: String) -> String:
	var s: NakamaSession = await client.authenticate_email_async(email.strip_edges(), password, null, false)
	return await _finish_sign_in(s, email)

## Sign in as an account saved on this device, without the password while its
## refresh token is still valid. Returns "" on success, "PASSWORD" if the user
## must type their password again, or an error message.
func sign_in_saved(uid: String) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_FILE) != OK or not cfg.has_section(uid):
		return "PASSWORD"
	var s := NakamaSession.new(cfg.get_value(uid, "token", ""), false, cfg.get_value(uid, "refresh", ""))
	if not s.is_valid() or s.is_refresh_expired():
		return "PASSWORD"
	if s.is_expired():
		s = await client.session_refresh_async(s)
		if s.is_exception():
			return "PASSWORD"
	return await _finish_sign_in(s, str(cfg.get_value(uid, "email", "")))

func sign_out() -> void:
	await leave_room()
	if socket:
		socket.close()
	socket = null
	session = null
	signed_in_changed.emit()

func _finish_sign_in(s: NakamaSession, email: String) -> String:
	if s.is_exception():
		return _friendly(s.get_exception())
	if socket:
		socket.close()
	session = s
	var err := await _connect_socket()
	if err != "":
		session = null
		return err
	var cfg := ConfigFile.new()
	cfg.load(ACCOUNTS_FILE)
	cfg.set_value(s.user_id, "username", s.username)
	cfg.set_value(s.user_id, "email", email.strip_edges())
	cfg.set_value(s.user_id, "token", s.token)
	cfg.set_value(s.user_id, "refresh", s.refresh_token)
	cfg.set_value(s.user_id, "last_used", int(Time.get_unix_time_from_system()))
	cfg.save(ACCOUNTS_FILE)
	signed_in_changed.emit()
	return ""

func _connect_socket() -> String:
	socket = Nakama.create_socket_from(client)
	socket.received_match_state.connect(_on_match_state)
	socket.received_match_presence.connect(_on_match_presence)
	socket.received_matchmaker_matched.connect(_on_matchmaker_matched)
	socket.closed.connect(_on_socket_closed)
	var res: NakamaAsyncResult = await socket.connect_async(session, true, 6)
	if res.is_exception():
		socket = null
		return "Can't reach the game server at %s. Check the server address and your internet." % server_host
	return ""

func _friendly(e: NakamaException) -> String:
	var m := e.message.to_lower()
	if e.status_code == -1 or m.contains("cannot connect") or m.contains("timeout") or m.contains("connect"):
		return "Can't reach the game server at %s. Check the server address and your internet." % server_host
	if m.contains("not found") or m.contains("invalid credentials"):
		return "Email or password is wrong."
	if m.contains("username is already in use"):
		return "That player name is taken. Try another."
	if m.contains("invalid email"):
		return "That email address doesn't look right."
	return e.message

# ---------------------------------------------------------------- rooms

func in_room() -> bool:
	return match_id != ""

## Host a private room for `gid`. The 4-character code is in `room_code`
## and is sent with `room_ready`. Returns "" on success or an error message.
func create_room(gid: String) -> String:
	if not is_signed_in():
		return "You're signed out. Sign in again."
	await leave_room()
	for attempt in 5:
		var code := ""
		for i in 4:
			code += CODE_CHARS[randi() % CODE_CHARS.length()]
		var m = await socket.create_match_async(_room_name(gid, code))
		if m.is_exception():
			return _friendly(m.get_exception())
		if _others(m.presences).is_empty():
			_enter(m, gid, code, true)
			status_changed.emit("Room %s is open. Waiting for another player..." % code)
			room_ready.emit(code)
			return ""
		await socket.leave_match_async(m.match_id) # code already in use: try another
	return "Couldn't open a room. Try again."

## Join a friend's room by its code. Returns "" on success or an error message.
func join_room(gid: String, code: String) -> String:
	if not is_signed_in():
		return "You're signed out. Sign in again."
	code = code.strip_edges().to_upper()
	if code.length() != 4:
		return "Room codes are 4 characters."
	await leave_room()
	var m = await socket.create_match_async(_room_name(gid, code))
	if m.is_exception():
		return _friendly(m.get_exception())
	var others := _others(m.presences)
	if others.is_empty():
		await socket.leave_match_async(m.match_id)
		return "No open room with code %s." % code
	_enter(m, gid, code, false)
	for p in others:
		_add_peer(p)
	return ""

## Find any other player who wants the same game.
func quick_match(gid: String) -> String:
	if not is_signed_in():
		return "You're signed out. Sign in again."
	await leave_room()
	var t = await socket.add_matchmaker_async("+properties.game:%s" % gid, 2, 2, {"game": gid})
	if t.is_exception():
		return _friendly(t.get_exception())
	_ticket = t.ticket
	_searching_game = gid
	status_changed.emit("Looking for another player...")
	return ""

func _on_matchmaker_matched(matched) -> void:
	if matched.ticket != _ticket:
		return
	_ticket = ""
	# Everyone agrees on the host: the player with the smallest session id.
	var ids: Array = []
	for u in matched.users:
		ids.append(u.presence.session_id)
	ids.sort()
	var m = await socket.join_matched_async(matched)
	if m.is_exception():
		connection_error.emit("Couldn't join the match: " + m.get_exception().message)
		return
	_enter(m, _searching_game, "", ids[0] == m.self_user.session_id)
	for p in _others(m.presences):
		_add_peer(p)

## Leave the current room or stop searching. Safe to call any time.
func leave_room() -> void:
	if socket and socket.is_connected_to_host():
		if _ticket != "":
			await socket.remove_matchmaker_async(_ticket)
		if match_id != "":
			await socket.leave_match_async(match_id)
	_ticket = ""
	match_id = ""
	room_code = ""
	game_id = ""
	is_host = false
	peers.clear()

func _room_name(gid: String, code: String) -> String:
	return "%s-%s" % [gid, code]

func _enter(m, gid: String, code: String, host: bool) -> void:
	match_id = m.match_id
	game_id = gid
	room_code = code
	is_host = host
	peers.clear()

func _others(presences: Array) -> Array:
	var me := ""
	if session:
		me = session.user_id
	return presences.filter(func(p): return p.user_id != me)

func _add_peer(p) -> void:
	if peers.has(p.session_id):
		return
	peers[p.session_id] = p.username
	# Deferred so callers finish their own setup before the game reacts.
	call_deferred("emit_signal", "peer_connected", p.session_id, p.username)

func _on_match_presence(e) -> void:
	if e.match_id != match_id:
		return
	for p in e.leaves:
		if peers.erase(p.session_id):
			peer_disconnected.emit(p.session_id)
	for p in _others(e.joins):
		_add_peer(p)

func _on_match_state(state) -> void:
	if state.match_id == match_id and state.op_code == OP_GAME:
		payload_received.emit(state.data)

# ---------------------------------------------------------------- reconnect

func _on_socket_closed() -> void:
	if _reconnecting or session == null:
		return
	_reconnecting = true
	connection_error.emit("Lost connection to the game server. Reconnecting...")
	for attempt in 20:
		await get_tree().create_timer(3.0).timeout
		if session == null:
			break
		if session.is_expired():
			var s = await client.session_refresh_async(session)
			if not s.is_exception():
				session = s
		if await _connect_socket() == "":
			await _rejoin()
			break
	_reconnecting = false

func _rejoin() -> void:
	if match_id == "":
		return
	var m
	if room_code != "":
		m = await socket.create_match_async(_room_name(game_id, room_code))
	else:
		m = await socket.join_match_async(match_id)
	if m.is_exception():
		connection_error.emit("Couldn't get back into the room.")
		return
	match_id = m.match_id
	for p in _others(m.presences):
		peers.erase(p.session_id)
		_add_peer(p)

# ---------------------------------------------------------------- NearbyBridge-compatible API

func sendJson(json_text: String) -> void:
	if socket and match_id != "":
		socket.send_match_state_async(match_id, OP_GAME, json_text)

## The host is already in its room; nothing to re-advertise.
func startAdvertising(_name: String = "") -> void:
	pass

## The other player stays in the room and waits for the host to come back.
func startDiscovery() -> void:
	pass

func stopAll() -> void:
	leave_room()
