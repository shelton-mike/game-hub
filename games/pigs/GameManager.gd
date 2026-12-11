extends Node

signal state_updated

enum PigPos {
	SIDE_NO_DOT,
	SIDE_DOT,
	RAZORBACK,
	TROTTER,
	SNOUTER,
	LEANING_JOWLER
}

const POS_NAMES := {
	PigPos.SIDE_NO_DOT: "Side (Plain)",
	PigPos.SIDE_DOT: "Side (Dot)",
	PigPos.RAZORBACK: "Razorback",
	PigPos.TROTTER: "Trotter",
	PigPos.SNOUTER: "Snouter",
	PigPos.LEANING_JOWLER: "Leaning Jowler"
}

const SINGLE_POINTS := {
	PigPos.SIDE_NO_DOT: 0,
	PigPos.SIDE_DOT: 0,
	PigPos.RAZORBACK: 5,
	PigPos.TROTTER: 5,
	PigPos.SNOUTER: 10,
	PigPos.LEANING_JOWLER: 15
}

const DOUBLE_POINTS := {
	PigPos.SIDE_NO_DOT: 1,
	PigPos.SIDE_DOT: 1,
	PigPos.RAZORBACK: 20,
	PigPos.TROTTER: 20,
	PigPos.SNOUTER: 40,
	PigPos.LEANING_JOWLER: 60
}

const WEIGHTS := [
	[0.350, PigPos.SIDE_NO_DOT],
	[0.652, PigPos.SIDE_DOT],
	[0.876, PigPos.RAZORBACK],
	[0.964, PigPos.TROTTER],
	[0.994, PigPos.SNOUTER],
	[1.000, PigPos.LEANING_JOWLER]
]

const TARGET_SCORE := 100
const OINKER_CHANCE := 0.005
const HOG_CALL_MIN_SCORE := 20

var scores: Array[int] = [0, 0]
var turn_points: int = 0
var current_turn: int = 0
var last_pig_1: int = PigPos.SIDE_NO_DOT
var last_pig_2: int = PigPos.SIDE_NO_DOT
var last_roll_title: String = "Tap Roll Pigs to begin!"
var last_roll_delta: int = 0
var last_event_type: String = "NONE"
var game_over: bool = false
var winner_index: int = -1
var local_pass_and_play: bool = false
var vs_bot: bool = false      # one phone against the computer (the computer is player 2)
var bot_hold: bool = false    # set while the hog call window is open, so the computer waits
var is_host: bool = false
var _bot_busy: bool = false

var bot_delay := 1.8        # seconds between the computer's throws (the roll animation runs in this time)
var bot_first_delay := 2.6  # a little longer before its first throw, so you have time for a hog call

# Active Hog Call state for the upcoming throw
var hog_caller: int = -1 # -1 = none, 0 = P1, 1 = P2
var hog_call_p1: int = -1
var hog_call_p2: int = -1

func _ready() -> void:
	randomize()
	state_updated.connect(_bot_step)

## True when this phone runs the whole game itself (no network).
func _local() -> bool:
	return local_pass_and_play or vs_bot

func player_name(i: int) -> String:
	if vs_bot:
		return "You" if i == 0 else "The computer"
	if local_pass_and_play:
		return "Player %d" % (i + 1)
	return PigsNet.player_name(i)

func get_local_player_index() -> int:
	if vs_bot:
		return 0
	if local_pass_and_play:
		return current_turn
	return 0 if PigsNet.is_host else 1

func is_my_turn() -> bool:
	if game_over:
		return false
	if local_pass_and_play:
		return true
	if vs_bot:
		return current_turn == 0
	return get_local_player_index() == current_turn

func can_hog_call() -> bool:
	if game_over or hog_caller != -1:
		return false
	var non_roller := 1 - current_turn
	if scores[non_roller] < HOG_CALL_MIN_SCORE:
		return false
	if local_pass_and_play:
		return true
	return get_local_player_index() == non_roller

func format_combo_name(p1: int, p2: int) -> String:
	if p1 == p2:
		if p1 == PigPos.SIDE_DOT or p1 == PigPos.SIDE_NO_DOT:
			return "Sider (%s)" % POS_NAMES[p1]
		return "Double %s" % POS_NAMES[p1]
	if p1 == PigPos.SIDE_DOT or p1 == PigPos.SIDE_NO_DOT:
		return "%s + %s" % [POS_NAMES[p2], POS_NAMES[p1]]
	if p2 == PigPos.SIDE_DOT or p2 == PigPos.SIDE_NO_DOT:
		return "%s + %s" % [POS_NAMES[p1], POS_NAMES[p2]]
	return "%s + %s" % [POS_NAMES[p1], POS_NAMES[p2]]

func start_new_match(single_phone: bool = false, vs_computer: bool = false) -> void:
	local_pass_and_play = single_phone and not vs_computer
	vs_bot = vs_computer
	bot_hold = false
	scores = [0, 0]
	turn_points = 0
	current_turn = 0
	last_pig_1 = PigPos.SIDE_NO_DOT
	last_pig_2 = PigPos.SIDE_NO_DOT
	last_roll_title = "Your turn: roll the pigs!" if vs_bot else "%s rolls first!" % player_name(0)
	last_roll_delta = 0
	last_event_type = "NONE"
	game_over = false
	winner_index = -1
	_clear_hog_call()
	_broadcast_state()
	state_updated.emit()

func request_hog_call(p1: int, p2: int) -> void:
	if not can_hog_call():
		return
	var caller_idx := 1 - current_turn
	if _local() or PigsNet.is_host:
		submit_hog_call(caller_idx, p1, p2)
	else:
		PigsNet.send_action({ "type": "HOG_CALL", "pig1": p1, "pig2": p2 })

func submit_hog_call(caller_idx: int, p1: int, p2: int) -> void:
	if game_over or hog_caller != -1:
		return
	if caller_idx != (1 - current_turn) or scores[caller_idx] < HOG_CALL_MIN_SCORE:
		return
	# Reject Pig Out predictions
	if (p1 == PigPos.SIDE_DOT and p2 == PigPos.SIDE_NO_DOT) or (p1 == PigPos.SIDE_NO_DOT and p2 == PigPos.SIDE_DOT):
		return
	hog_caller = caller_idx
	hog_call_p1 = p1
	hog_call_p2 = p2
	last_roll_title = "SOOEE! %s calls %s!" % [player_name(caller_idx), format_combo_name(p1, p2)]
	last_event_type = "HOG_CALL"
	_broadcast_state()
	state_updated.emit()

func request_roll() -> void:
	if not is_my_turn():
		return
	if _local() or PigsNet.is_host:
		_execute_roll()
	else:
		PigsNet.send_action({ "type": "ROLL" })

func request_pass() -> void:
	if not is_my_turn() or turn_points <= 0:
		return
	if _local() or PigsNet.is_host:
		_execute_pass()
	else:
		PigsNet.send_action({ "type": "PASS" })

func request_rematch() -> void:
	if vs_bot:
		start_new_match(false, true)
	elif local_pass_and_play:
		start_new_match(true)
	else:
		PigsNet.request_rematch()

func execute_remote_roll(player_idx: int) -> void:
	if PigsNet.is_host and current_turn == player_idx and not game_over:
		_execute_roll()

func execute_remote_pass(player_idx: int) -> void:
	if PigsNet.is_host and current_turn == player_idx and not game_over and turn_points > 0:
		_execute_pass()

func _clear_hog_call() -> void:
	hog_caller = -1
	hog_call_p1 = -1
	hog_call_p2 = -1

func _roll_single_pig() -> int:
	var r := randf()
	for entry in WEIGHTS:
		if r <= entry[0]:
			return entry[1]
	return PigPos.LEANING_JOWLER

func _matches_hog_call(p1: int, p2: int) -> bool:
	return (p1 == hog_call_p1 and p2 == hog_call_p2) or (p1 == hog_call_p2 and p2 == hog_call_p1)

func _execute_roll() -> void:
	var p1 := _roll_single_pig()
	var p2 := _roll_single_pig()
	last_pig_1 = p1
	last_pig_2 = p2

	var active_caller := hog_caller
	var had_call := active_caller != -1
	var call_hit := had_call and _matches_hog_call(p1, p2)
	_clear_hog_call()

	# 1. Check Oinker (0 pts scored, so 2x0 = 0 Hog Call penalty)
	if randf() < OINKER_CHANCE:
		scores[current_turn] = 0
		turn_points = 0
		last_roll_delta = 0
		last_roll_title = "OINKER! Pigs touched — Total score wiped to 0!"
		if had_call:
			last_roll_title += " (Hog Call: 0 pt swing)"
		last_event_type = "OINKER"
		current_turn = 1 - current_turn
		_broadcast_state()
		state_updated.emit()
		return

	# 2. Check Pig Out (0 pts scored, so 2x0 = 0 Hog Call penalty)
	if (p1 == PigPos.SIDE_DOT and p2 == PigPos.SIDE_NO_DOT) or (p1 == PigPos.SIDE_NO_DOT and p2 == PigPos.SIDE_DOT):
		turn_points = 0
		last_roll_delta = 0
		last_roll_title = "PIG OUT! Opposite sides — Turn points lost!"
		if had_call:
			last_roll_title += " (Hog Call: 0 pt swing)"
		last_event_type = "PIG_OUT"
		current_turn = 1 - current_turn
		_broadcast_state()
		state_updated.emit()
		return

	# 3. Calculate base throw points
	var pts := 0
	var desc := ""
	if p1 == p2:
		pts = DOUBLE_POINTS[p1]
		if p1 == PigPos.SIDE_DOT or p1 == PigPos.SIDE_NO_DOT:
			desc = "Sider! (+1 pt)"
		else:
			desc = "Double %s! (+%d pts)" % [POS_NAMES[p1], pts]
	else:
		pts = SINGLE_POINTS[p1] + SINGLE_POINTS[p2]
		if p1 == PigPos.SIDE_DOT or p1 == PigPos.SIDE_NO_DOT:
			desc = "%s! (+%d pts)" % [POS_NAMES[p2], pts]
		elif p2 == PigPos.SIDE_DOT or p2 == PigPos.SIDE_NO_DOT:
			desc = "%s! (+%d pts)" % [POS_NAMES[p1], pts]
		else:
			desc = "Mixed: %s + %s! (+%d pts)" % [POS_NAMES[p1], POS_NAMES[p2], pts]

	# 4. Apply Hog Call double-point swing if active
	if had_call:
		var swing := pts * 2
		if call_hit:
			scores[active_caller] += swing
			scores[current_turn] = maxi(0, scores[current_turn] - swing)
			last_roll_delta = swing
			last_roll_title = "HOG CALL HIT! %s +%d, %s -%d" % [
				player_name(active_caller), swing, player_name(current_turn), swing
			]
			last_event_type = "SCORE"
		else:
			scores[active_caller] = maxi(0, scores[active_caller] - swing)
			turn_points += swing
			last_roll_delta = swing
			last_roll_title = "Bad hog call! %s. %s -%d, %s +%d to the pot" % [
				format_combo_name(p1, p2), player_name(active_caller), swing, player_name(current_turn), swing
			]
			last_event_type = "SCORE"
	else:
		turn_points += pts
		last_roll_delta = pts
		last_roll_title = desc
		last_event_type = "SCORE"

	# 5. Check if either player reached 100 points
	if had_call and call_hit and scores[active_caller] >= TARGET_SCORE:
		game_over = true
		winner_index = active_caller
		last_roll_title = "HOG CALL WIN! %s reaches %d pts!" % [player_name(winner_index), scores[winner_index]]
		last_event_type = "WIN"
	elif scores[current_turn] + turn_points >= TARGET_SCORE:
		scores[current_turn] += turn_points
		turn_points = 0
		game_over = true
		winner_index = current_turn
		last_roll_title = "%s wins with %d points!" % [player_name(winner_index), scores[winner_index]]
		last_event_type = "WIN"

	_broadcast_state()
	state_updated.emit()

func _execute_pass() -> void:
	var banked := turn_points
	scores[current_turn] += banked
	turn_points = 0
	last_roll_delta = banked
	_clear_hog_call()

	if scores[current_turn] >= TARGET_SCORE:
		game_over = true
		winner_index = current_turn
		last_roll_title = "%s wins with %d points!" % [player_name(winner_index), scores[winner_index]]
		last_event_type = "WIN"
	else:
		last_roll_title = "%s banked %d pts! Passing pigs to %s." % [player_name(current_turn), banked, player_name(1 - current_turn).to_lower() if vs_bot else player_name(1 - current_turn)]
		last_event_type = "BANK"
		current_turn = 1 - current_turn

	_broadcast_state()
	state_updated.emit()

func _broadcast_state() -> void:
	if _local() or not PigsNet.is_host:
		return
	var payload := {
		"type": "SYNC_STATE",
		"scores": scores,
		"turn_points": turn_points,
		"current_turn": current_turn,
		"last_pig_1": last_pig_1,
		"last_pig_2": last_pig_2,
		"last_roll_title": last_roll_title,
		"last_roll_delta": last_roll_delta,
		"last_event_type": last_event_type,
		"game_over": game_over,
		"winner_index": winner_index,
		"hog_caller": hog_caller,
		"hog_call_p1": hog_call_p1,
		"hog_call_p2": hog_call_p2
	}
	PigsNet.send_state(payload)

func apply_remote_state(data: Dictionary) -> void:
	var raw_scores: Array = data.get("scores", [0, 0])
	scores = [int(raw_scores[0]), int(raw_scores[1])]
	turn_points = int(data.get("turn_points", 0))
	current_turn = int(data.get("current_turn", 0))
	last_pig_1 = int(data.get("last_pig_1", 0))
	last_pig_2 = int(data.get("last_pig_2", 0))
	last_roll_title = str(data.get("last_roll_title", ""))
	last_roll_delta = int(data.get("last_roll_delta", 0))
	last_event_type = str(data.get("last_event_type", "NONE"))
	game_over = bool(data.get("game_over", false))
	winner_index = int(data.get("winner_index", -1))
	hog_caller = int(data.get("hog_caller", -1))
	hog_call_p1 = int(data.get("hog_call_p1", -1))
	hog_call_p2 = int(data.get("hog_call_p2", -1))
	state_updated.emit()

# ------------------------------------------------------------------ computer player

## The computer's turn: wait (so the throw animation and any hog call can
## happen), then roll or bank.
func _bot_step() -> void:
	if not vs_bot or game_over or current_turn != 1 or _bot_busy:
		return
	_bot_busy = true
	await get_tree().create_timer(bot_first_delay if turn_points == 0 else bot_delay).timeout
	while bot_hold and vs_bot:
		await get_tree().create_timer(0.25).timeout
	_bot_busy = false
	if not vs_bot or game_over or current_turn != 1:
		return
	if turn_points > 0 and bot_should_bank(scores[1], scores[0], turn_points):
		_execute_pass()
	else:
		_execute_roll()

## When to stop rolling: bank around 20 points a turn, push harder when behind
## or when the other player is close to winning, and play safe near the finish.
static func bot_should_bank(mine: int, theirs: int, pot: int) -> bool:
	if mine + pot >= TARGET_SCORE:
		return true
	var target := 20
	if theirs >= 80:
		target = 35          # they're about to win: go for it
	elif theirs - mine >= 30:
		target = 28          # well behind: take more risk
	elif mine - theirs >= 30:
		target = 15          # well ahead: bank early
	if mine + pot >= 85:
		target = mini(target, 10)   # close to 100: small safe steps
	return pot >= target