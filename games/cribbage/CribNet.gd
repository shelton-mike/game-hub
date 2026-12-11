extends Node
## Cribbage networking (autoload "CribNet"), on the same pattern as PigsNet.
## Messages: guest -> host DISCARD, PLAY, READY, REMATCH, REQUEST_SYNC;
## host -> guest SYNC_STATE. The host phone runs the rules.

const GAME_ID := "cribbage"
const TABLE_SCENE := "res://games/cribbage/Table.tscn"

signal connection_status_changed(status_text: String, is_connected: bool)
signal match_ready()

var is_host := false
var is_connected := false
var match_in_progress := false

func _ready() -> void:
	Online.peer_connected.connect(_guard_peer_connected)
	Online.peer_disconnected.connect(_guard_peer_disconnected)
	Online.payload_received.connect(_guard_payload)
	Online.connection_error.connect(_guard_error)
	Online.status_changed.connect(_guard_status)

func _mine() -> bool:
	return Online.game_id == GAME_ID and not CribGame.vs_bot

func _guard_peer_connected(id: String, status: String) -> void:
	if _mine():
		_on_peer_connected(id, status)

func _guard_peer_disconnected(id: String) -> void:
	if _mine():
		_on_peer_disconnected(id)

func _guard_payload(text: String) -> void:
	if _mine():
		_on_payload_received(text)

func _guard_error(msg: String) -> void:
	if _mine():
		_on_connection_error(msg)

func _guard_status(text: String) -> void:
	if _mine():
		emit_signal("connection_status_changed", text, is_connected)

# ---- called by the hub's room screen

func host_game() -> void:
	_reset(true)
	emit_signal("connection_status_changed", "Opening a room...", false)
	var err: String = await Online.create_room(GAME_ID)
	if err != "":
		emit_signal("connection_status_changed", err, false)

func join_game(code: String = "") -> void:
	_reset(false)
	emit_signal("connection_status_changed", "Joining room %s..." % code.to_upper(), false)
	var err: String = await Online.join_room(GAME_ID, code)
	if err != "":
		emit_signal("connection_status_changed", err, false)

func quick_match() -> void:
	_reset(false)
	var err: String = await Online.quick_match(GAME_ID)
	if err != "":
		emit_signal("connection_status_changed", err, false)

## Hands are secret, so there is no shared-phone mode (Games.gd hides it).
func start_single_phone() -> void:
	start_vs_computer()

## One phone: play against the computer.
func start_vs_computer() -> void:
	_reset(true)
	CribGame.vs_bot = true
	CribGame.names = [Online.username() if Online.username() != "" else "You", "Computer"]
	CribGame.start_new_match()
	get_tree().change_scene_to_file(TABLE_SCENE)

func _reset(host: bool) -> void:
	is_host = host
	is_connected = false
	match_in_progress = false
	CribGame.vs_bot = false
	CribGame.is_host = host
	CribGame.me = 0 if host else 1
	CribGame.phase = CribGame.Phase.WAITING
	CribGame.names = ["", ""]

# ---- moves from the table

## Send a move: the host applies it directly, the guest sends it to the host.
func act(d: Dictionary) -> void:
	if is_host:
		CribGame.apply_action(CribGame.me, d)
	elif is_connected:
		Online.sendJson(JSON.stringify(d))

func send_state(state: Dictionary) -> void:
	if is_connected:
		Online.sendJson(JSON.stringify(state))

func request_sync() -> void:
	if not is_host and is_connected:
		Online.sendJson(JSON.stringify({"type": "REQUEST_SYNC"}))

func cancel_or_leave() -> void:
	is_connected = false
	match_in_progress = false
	if CribGame.vs_bot:
		CribGame.stop_bot()
		return
	Online.stopAll()
	emit_signal("connection_status_changed", "Disconnected.", false)

# ---- connection events

func _on_peer_connected(_id: String, peer_name: String) -> void:
	# Quick match decides the host only once the match is found.
	is_host = Online.is_host
	CribGame.is_host = is_host
	CribGame.me = 0 if is_host else 1
	is_connected = true
	emit_signal("connection_status_changed", "Connected!", true)

	if is_host:
		CribGame.names = [Online.username(), peer_name]
		emit_signal("match_ready")
		await get_tree().create_timer(0.25).timeout
		if not match_in_progress:
			match_in_progress = true
			CribGame.start_new_match()
		else:
			send_state(CribGame.to_dict(1))
	else:
		var resuming := match_in_progress
		match_in_progress = true
		if not resuming:
			emit_signal("match_ready")
		await get_tree().create_timer(0.3).timeout
		request_sync()

func _on_peer_disconnected(_id: String) -> void:
	is_connected = false
	if match_in_progress:
		if is_host:
			emit_signal("connection_status_changed", "Other player left. Waiting for them to come back...", false)
		else:
			emit_signal("connection_status_changed", "Lost the host. Waiting for them to come back...", false)
	else:
		emit_signal("connection_status_changed", "Peer disconnected.", false)

func _on_connection_error(msg: String) -> void:
	is_connected = false
	emit_signal("connection_status_changed", "Error: " + msg, false)

func _on_payload_received(json_text: String) -> void:
	var parsed = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var t: String = parsed.get("type", "")
	if is_host:
		if t == "REQUEST_SYNC":
			send_state(CribGame.to_dict(1))
		else:
			CribGame.apply_action(1, parsed)
	elif t == "SYNC_STATE":
		CribGame.apply_remote_state(parsed)
