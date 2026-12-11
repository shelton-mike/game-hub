extends Node
## Rook Over the Top networking. This is the game's original NetworkSync.gd with
## the Nearby transport swapped for the hub's internet connection (Online).
## The message protocol (BID, DISCARD_NEST, SET_TRUMP, PLAY_CARD, REMATCH,
## REQUEST_SYNC, SYNC_STATE) is unchanged. The host phone runs the rules.

const GAME_ID := "rook"
const TABLE_SCENE := "res://games/rook/GameTable.tscn"

signal connection_status_changed(status_text: String, is_connected: bool)
signal match_ready()

var nearby: Object = null
var is_host := false
var is_connected := false
var match_in_progress := false
var names: Array = ["", ""]   # [host, guest]

## The name to show for player p (0 = host, 1 = guest).
func player_name(p: int) -> String:
	var n: String = names[p] if p >= 0 and p < names.size() else ""
	return n if n != "" else "Player %d" % (p + 1)

func _ready() -> void:
	nearby = Online
	Online.peer_connected.connect(_guard_peer_connected)
	Online.peer_disconnected.connect(_guard_peer_disconnected)
	Online.payload_received.connect(_guard_payload)
	Online.connection_error.connect(_guard_error)
	Online.status_changed.connect(_guard_status)

func _mine() -> bool:
	return Online.game_id == GAME_ID and not RookGame.vs_bot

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

## Rook keeps each hand secret, so it has no one-phone mode (Games.gd sets
## "single": false and the room screen hides that button).
func start_single_phone() -> void:
	emit_signal("connection_status_changed", "Rook needs two phones.", false)

## One phone against the computer: you are player 1 and deal first.
func start_vs_computer() -> void:
	_reset(true)
	RookGame.vs_bot = true
	names = [Online.username() if Online.username() != "" else "You", "Computer"]
	RookGame.start_new_match(true)
	get_tree().change_scene_to_file(TABLE_SCENE)

func _reset(host: bool) -> void:
	RookGame.vs_bot = false
	names = [Online.username(), ""] if host else ["", Online.username()]
	is_host = host
	RookGame.is_host = host
	is_connected = false
	match_in_progress = false

# ---- original game networking, unchanged apart from the transport

func send_state(state_dict: Dictionary) -> void:
	if nearby and is_connected:
		nearby.sendJson(JSON.stringify(state_dict))

func send_action(action_dict: Dictionary) -> void:
	if nearby and is_connected:
		nearby.sendJson(JSON.stringify(action_dict))

func request_rematch() -> void:
	if is_host:
		RookGame.start_new_match(true)
	else:
		send_action({ "type": "REMATCH" })

func cancel_or_leave() -> void:
	is_connected = false
	match_in_progress = false
	if RookGame.vs_bot:
		RookGame.vs_bot = false
		RookGame.current_phase = RookGame.Phase.LOBBY
		return
	if nearby:
		nearby.stopAll()
	emit_signal("connection_status_changed", "Disconnected.", false)

func _on_peer_connected(_endpoint_id: String, peer_name: String) -> void:
	# Quick match decides the host only once the match is found.
	is_host = Online.is_host
	names = [Online.username(), peer_name] if is_host else [peer_name, Online.username()]
	RookGame.is_host = is_host
	is_connected = true
	emit_signal("connection_status_changed", "Connected!", true)

	if is_host:
		emit_signal("match_ready")
		await get_tree().create_timer(0.25).timeout
		if not match_in_progress:
			match_in_progress = true
			RookGame.start_new_match(true)
		else:
			RookGame._broadcast_state()
	else:
		var resuming := match_in_progress
		match_in_progress = true
		RookGame.is_host = false
		if not resuming:
			emit_signal("match_ready")
		# The original never asked for the deal and relied on the host's first
		# broadcast arriving after the table opened; ask explicitly.
		await get_tree().create_timer(0.3).timeout
		request_sync()

func _on_peer_disconnected(_endpoint_id: String) -> void:
	is_connected = false
	if match_in_progress:
		if is_host:
			emit_signal("connection_status_changed", "%s left. Waiting for them to come back..." % player_name(1), false)
		else:
			emit_signal("connection_status_changed", "Lost connection to %s. Waiting for them to come back..." % player_name(0), false)
	else:
		emit_signal("connection_status_changed", "Peer disconnected.", false)

func _on_connection_error(error_msg: String) -> void:
	is_connected = false
	emit_signal("connection_status_changed", "Error: " + error_msg, false)

func request_sync() -> void:
	if not is_host and is_connected:
		send_action({"type": "REQUEST_SYNC"})

func _on_payload_received(json_text: String) -> void:
	var parsed = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	var msg_type: String = parsed.get("type", "")

	if is_host:
		match msg_type:
			"BID":
				RookGame.submit_bid(1, int(parsed["amount"]))
			"DISCARD_NEST":
				RookGame.discard_to_nest(1, parsed["card_ids"])
			"SET_TRUMP":
				RookGame.select_trump(1, parsed["suit"])
			"PLAY_CARD":
				RookGame.play_card(1, parsed["source"], int(parsed["index"]))
			"REMATCH":
				RookGame.start_new_match(true)
			"REQUEST_SYNC":
				RookGame._broadcast_state()
	else:
		if msg_type == "SYNC_STATE":
			RookGame.apply_remote_state(parsed)
