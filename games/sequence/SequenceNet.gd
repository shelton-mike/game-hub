extends Node
## Sequence networking. This is the game's original NetworkSync.gd with the
## Nearby transport swapped for the hub's internet connection (Online).
## The message protocol (PLAY_CARD, EXCHANGE_DEAD_CARD, REQUEST_REMATCH,
## FULL_SYNC, MOVE_REJECTED) is unchanged, plus REQUEST_SYNC so the guest can
## ask for the board when its screen opens. The host phone runs the rules.

const GAME_ID := "sequence"
const TABLE_SCENE := "res://games/sequence/GameBoard.tscn"

signal connection_status_changed(status_text: String, is_connected: bool)
signal match_ready()

var nearby: Object = null
var is_host := false
var is_connected := false
var match_in_progress := false
var names := {1: "", 2: ""}   # player 1 (host, blue) and player 2 (guest, red)

## The name to show for a player on this phone.
func player_name(id: int) -> String:
	var n: String = names.get(id, "")
	if n == "":
		n = "Player %d" % id
	return n

func _ready() -> void:
	nearby = Online
	Online.peer_connected.connect(_guard_peer_connected)
	Online.peer_disconnected.connect(_guard_peer_disconnected)
	Online.payload_received.connect(_guard_payload)
	Online.connection_error.connect(_guard_error)
	Online.status_changed.connect(_guard_status)
	SeqGame.move_rejected.connect(_on_host_move_rejected)

func _mine() -> bool:
	return Online.game_id == GAME_ID and not SeqGame.vs_bot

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

## Sequence keeps each hand secret, so it has no one-phone mode (Games.gd sets
## "single": false and the room screen hides that button).
func start_single_phone() -> void:
	emit_signal("connection_status_changed", "Sequence needs two phones.", false)

## One phone against the computer: you are player 1, the computer player 2.
func start_vs_computer() -> void:
	_reset(true)
	SeqGame.vs_bot = true
	names = {1: Online.username() if Online.username() != "" else "You", 2: "Computer"}
	SeqGame.start_new_game()
	get_tree().change_scene_to_file(TABLE_SCENE)

func _reset(host: bool) -> void:
	SeqGame.vs_bot = false
	names = {1: Online.username(), 2: ""} if host else {1: "", 2: Online.username()}
	is_host = host
	is_connected = false
	match_in_progress = false
	# Forget any previous game so a new board never shows old chips.
	SeqGame.chips.clear()
	SeqGame.locked_cells.clear()
	SeqGame.hands = { 1: [], 2: [] }
	SeqGame.match_active = false

# ---- sending

func send_action(action_dict: Dictionary) -> void:
	if nearby and is_connected:
		nearby.sendJson(JSON.stringify(action_dict))

## Host only: send the guest the board, its hand, scores and turn.
func send_sync() -> void:
	if is_host and nearby and is_connected:
		nearby.sendJson(SeqGame.get_sync_payload_for_player_2())

func request_sync() -> void:
	if not is_host and is_connected:
		send_action({ "type": "REQUEST_SYNC" })

# ---- original game networking, unchanged apart from the transport

func request_rematch() -> void:
	if is_host:
		SeqGame.start_new_game()
		send_sync()
	else:
		send_action({ "type": "REQUEST_REMATCH" })

func cancel_or_leave() -> void:
	is_connected = false
	match_in_progress = false
	if SeqGame.vs_bot:
		SeqGame.vs_bot = false
		SeqGame.match_active = false
		return
	if nearby:
		nearby.stopAll()
	emit_signal("connection_status_changed", "Disconnected.", false)

func _on_peer_connected(_endpoint_id: String, peer_name: String) -> void:
	# Quick match decides the host only once the match is found.
	is_host = Online.is_host
	if is_host:
		names = {1: Online.username(), 2: peer_name}
	else:
		names = {1: peer_name, 2: Online.username()}
	is_connected = true
	emit_signal("connection_status_changed", "Connected!", true)

	var resuming := match_in_progress
	match_in_progress = true
	if is_host:
		if not resuming:
			SeqGame.start_new_game()
		send_sync()
		if not resuming:
			emit_signal("match_ready")
	else:
		if not resuming:
			emit_signal("match_ready")
		await get_tree().create_timer(0.3).timeout
		request_sync()

func _on_peer_disconnected(_endpoint_id: String) -> void:
	is_connected = false
	if match_in_progress:
		if is_host:
			emit_signal("connection_status_changed", "%s left. Waiting for them to come back..." % player_name(2), false)
		else:
			emit_signal("connection_status_changed", "Lost connection to %s. Waiting for them to come back..." % player_name(1), false)
	else:
		emit_signal("connection_status_changed", "Peer disconnected.", false)

func _on_connection_error(error_msg: String) -> void:
	is_connected = false
	emit_signal("connection_status_changed", "Error: " + error_msg, false)

func _on_host_move_rejected(player_id: int, reason: String) -> void:
	if is_host and player_id == 2:
		send_action({ "type": "MOVE_REJECTED", "reason": reason })

func _on_payload_received(json_text: String) -> void:
	var data = JSON.parse_string(json_text)
	if typeof(data) != TYPE_DICTIONARY:
		return

	var msg_type: String = data.get("type", "")

	if is_host:
		match msg_type:
			"PLAY_CARD":
				if SeqGame.submit_move(2, data["card"], int(data["row"]), int(data["col"])):
					send_sync()
			"EXCHANGE_DEAD_CARD":
				if SeqGame.exchange_dead_card(2, data["card"]):
					send_sync()
			"REQUEST_REMATCH":
				SeqGame.start_new_game()
				send_sync()
			"REQUEST_SYNC":
				send_sync()
	else:
		if msg_type == "FULL_SYNC":
			var raw_scores: Dictionary = data.get("scores", {})
			var parsed_scores := {
				1: int(raw_scores.get("1", 0)),
				2: int(raw_scores.get("2", 0))
			}
			var winner := int(data.get("winner", 0))
			# Keep a copy in SeqGame so a board screen that opens later can show it.
			SeqGame.chips = data.get("chips", [])
			SeqGame.locked_cells = data.get("locked", [])
			SeqGame.hands[2] = data.get("hand", [])
			SeqGame.scores = parsed_scores
			SeqGame.current_turn = int(data.get("turn", 1))
			SeqGame.match_active = winner == 0
			SeqGame.emit_signal("hand_updated", 2, SeqGame.hands[2])
			SeqGame.emit_signal("board_updated", SeqGame.chips, parsed_scores, SeqGame.current_turn)
			if winner > 0:
				SeqGame.emit_signal("game_over", winner)
		elif msg_type == "MOVE_REJECTED":
			SeqGame.emit_signal("move_rejected", 2, data.get("reason", "Action rejected."))
