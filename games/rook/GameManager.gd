extends Node

signal state_updated
signal round_ended(summary: Dictionary)
signal game_over(winner_peer: int)
signal play_sfx(sfx_name: String)

enum Phase { LOBBY, BIDDING, NEST_EXCHANGE, TRUMP_SELECT, PLAYING, ROUND_OVER, GAME_OVER }

const SUITS = ["RED", "YELLOW", "GREEN", "BLACK"]
const MIN_RANK = 4
const MAX_RANK = 14
const WINNING_SCORE = 200

var last_round_summary: Dictionary = {}
var is_host: bool = false
var current_phase: Phase = Phase.LOBBY
var dealer_peer: int = 0
var turn_peer: int = 0

var scores: Array[int] = [0, 0]
var round_points: Array[int] = [0, 0]

# Card dictionary format: {"suit": "RED", "rank": 14, "id": "RED_14"}
var hands: Array = [[], []]
# Battery: 5 slots per player. Each slot: {"down": CardOrNull, "up": CardOrNull}
var batteries: Array = [[], []]
var nest: Array = []

var high_bid: int = 45
var high_bidder: int = -1
var trump_suit: String = ""
var current_trick: Array = [] # [{"peer": 0, "card": Card, "source": "hand"|"battery", "slot": int}]
var lead_suit: String = ""

var vs_bot := false        # one phone against the computer (the computer is player 2)
var bot_delay := 1.2       # seconds the computer "thinks" before each move
var trick_pause := 2.5     # seconds a finished trick stays on the table
var _bot_busy := false

func _ready() -> void:
	state_updated.connect(_bot_step)

func start_new_match(host_flag: bool) -> void:
	is_host = RookNet.is_host
	scores = [0, 0]
	dealer_peer = 0
	if RookNet.is_host:
		start_new_round()

func start_new_round() -> void:
	var deck: Array = _build_deck()
	deck.shuffle()
	
	hands = [[], []]
	batteries = [[], []]
	nest = []
	round_points = [0, 0]
	high_bid = 45
	high_bidder = -1
	trump_suit = ""
	current_trick = []
	lead_suit = ""
	
	# Deal 10 cards to each hand
	for i in range(10):
		hands[0].append(deck.pop_back())
		hands[1].append(deck.pop_back())
	
	# Deal 5 face-down + 5 face-up battery cards per player
	for p in range(2):
		for s in range(5):
			batteries[p].append({
				"down": deck.pop_back(),
				"up": deck.pop_back()
			})
	
	# Remaining 4 cards form the nest
	for i in range(4):
		nest.append(deck.pop_back())
	
	_sort_hand(0)
	_sort_hand(1)
	
	current_phase = Phase.BIDDING
	turn_peer = dealer_peer # Official rule: dealer bids first (min 50)
	_broadcast_state()

func _build_deck() -> Array:
	var d: Array = []
	for s in SUITS:
		for r in range(MIN_RANK, MAX_RANK + 1):
			d.append({"suit": s, "rank": r, "id": "%s_%d" % [s, r]})
	return d

func _sort_hand(peer: int) -> void:
	hands[peer].sort_custom(func(a, b):
		if a["suit"] == b["suit"]:
			return a["rank"] > b["rank"]
		return SUITS.find(a["suit"]) < SUITS.find(b["suit"])
	)

func get_card_points(card: Dictionary) -> int:
	if card["rank"] == 5:
		return 5
	if card["rank"] == 10 or card["rank"] == 14:
		return 10
	return 0

func submit_bid(peer: int, amount: int) -> void:
	if current_phase != Phase.BIDDING or peer != turn_peer:
		return
	if not RookNet.is_host:
		RookNet.send_action({"type": "BID", "amount": amount})
		return
	
	if amount == 0: # Pass
		if high_bidder == -1:
			# If dealer passes immediately, opponent can take at 50 or redeal
			high_bidder = 1 - peer
			high_bid = 50
		current_phase = Phase.NEST_EXCHANGE
		turn_peer = high_bidder
		# Reveal nest to high bidder's hand temporarily
		for c in nest:
			hands[high_bidder].append(c)
		nest.clear()
		_sort_hand(high_bidder)
	else:
		if amount > high_bid and amount <= 100 and amount % 5 == 0:
			high_bid = amount
			high_bidder = peer
			turn_peer = 1 - peer
	play_sfx.emit("card_tap")
	_broadcast_state()

func discard_to_nest(peer: int, card_ids: Array) -> void:
	if current_phase != Phase.NEST_EXCHANGE or peer != high_bidder or card_ids.size() != 4:
		return
	if not RookNet.is_host:
		RookNet.send_action({"type": "DISCARD_NEST", "card_ids": card_ids})
		return
	
	var new_hand: Array = []
	for c in hands[peer]:
		if c["id"] in card_ids:
			nest.append(c)
		else:
			new_hand.append(c)
	hands[peer] = new_hand
	_sort_hand(peer)
	current_phase = Phase.TRUMP_SELECT
	_broadcast_state()

func select_trump(peer: int, suit: String) -> void:
	if current_phase != Phase.TRUMP_SELECT or peer != high_bidder or not (suit in SUITS):
		return
	if not RookNet.is_host:
		RookNet.send_action({"type": "SET_TRUMP", "suit": suit})
		return
	
	trump_suit = suit
	current_phase = Phase.PLAYING
	turn_peer = 1 - dealer_peer # Non-dealer leads first trick
	play_sfx.emit("trump_set")
	_broadcast_state()
	await get_tree().create_timer(0.15).timeout
	_broadcast_state()

func can_play_card(peer: int, card: Dictionary) -> bool:
	if current_phase != Phase.PLAYING or peer != turn_peer:
		return false
	if current_trick.is_empty():
		return true
	var req_suit: String = current_trick[0]["card"]["suit"]
	if card["suit"] == req_suit:
		return true
	# Check if player has any playable card of req_suit in hand or face-up battery
	for c in hands[peer]:
		if c["suit"] == req_suit:
			return false
	for slot in batteries[peer]:
		if slot["up"] != null and slot["up"]["suit"] == req_suit:
			return false
	return true

func play_card(peer: int, source: String, index: int) -> void:
	if current_phase != Phase.PLAYING or peer != turn_peer:
		return
	if not RookNet.is_host:
		RookNet.send_action({"type": "PLAY_CARD", "source": source, "index": index})
		return
	
	var card: Dictionary = {}
	if source == "hand":
		if index < 0 or index >= hands[peer].size():
			return
		card = hands[peer][index]
		if not can_play_card(peer, card):
			return
		hands[peer].remove_at(index)
	elif source == "battery":
		if index < 0 or index >= 5 or batteries[peer][index]["up"] == null:
			return
		card = batteries[peer][index]["up"]
		if not can_play_card(peer, card):
			return
		batteries[peer][index]["up"] = null
	else:
		return
	
	if current_trick.is_empty():
		lead_suit = card["suit"]
	
	current_trick.append({"peer": peer, "card": card, "source": source, "slot": index})
	play_sfx.emit("card_play")
	
	if current_trick.size() == 2:
		_broadcast_state()
		await get_tree().create_timer(trick_pause).timeout
		_resolve_trick()
	else:
		turn_peer = 1 - peer
		_broadcast_state()

func _resolve_trick() -> void:
	var p0_play = current_trick[0]
	var p1_play = current_trick[1]
	var winner_play = p0_play
	
	if _beats(p1_play["card"], p0_play["card"], lead_suit, trump_suit):
		winner_play = p1_play
	
	var trick_winner: int = winner_play["peer"]
	var pts: int = get_card_points(p0_play["card"]) + get_card_points(p1_play["card"])
	round_points[trick_winner] += pts
	
	# Flip any uncovered face-down battery cards after the trick
	for play in current_trick:
		if play["source"] == "battery":
			var p: int = play["peer"]
			var s: int = play["slot"]
			if batteries[p][s]["up"] == null and batteries[p][s]["down"] != null:
				batteries[p][s]["up"] = batteries[p][s]["down"]
				batteries[p][s]["down"] = null
	
	current_trick.clear()
	lead_suit = ""
	turn_peer = trick_winner
	play_sfx.emit("trick_win")
	
	# Check if all 15 tricks have been played
	if _is_round_finished():
		_score_round()
	else:
		_broadcast_state()

func _beats(challenger: Dictionary, current_best: Dictionary, lead: String, trump: String) -> bool:
	if challenger["suit"] == current_best["suit"]:
		return challenger["rank"] > current_best["rank"]
	if challenger["suit"] == trump:
		return true
	return false

func _is_round_finished() -> bool:
	if not hands[0].is_empty() or not hands[1].is_empty():
		return false
	for p in range(2):
		for slot in batteries[p]:
			if slot["up"] != null or slot["down"] != null:
				return false
	return true

func _score_round() -> void:
	# Last trick winner captures the nest points
	for c in nest:
		round_points[turn_peer] += get_card_points(c)
	
	var opp: int = 1 - high_bidder
	var made_bid: bool = round_points[high_bidder] >= high_bid
	
	if made_bid:
		scores[high_bidder] += round_points[high_bidder]
		scores[opp] += round_points[opp]
	else:
		# Over the Top penalty: bidder gets 0, opponent scores DOUBLE
		scores[opp] += round_points[opp] * 2
	
	dealer_peer = 1 - dealer_peer
	
	if scores[0] >= WINNING_SCORE or scores[1] >= WINNING_SCORE:
		current_phase = Phase.GAME_OVER
		var winner: int = 0 if scores[0] >= scores[1] else 1
		play_sfx.emit("win_fanfare")
		_broadcast_state()
		game_over.emit(winner)
	else:
		current_phase = Phase.ROUND_OVER
		last_round_summary = {
			"bidder": high_bidder,
			"bid": high_bid,
			"made": made_bid,
			"round_pts": round_points.duplicate(),
			"total_scores": scores.duplicate()
		}
		_broadcast_state()
		round_ended.emit({
			"bidder": high_bidder,
			"bid": high_bid,
			"made": made_bid,
			"round_pts": round_points.duplicate(),
			"total_scores": scores.duplicate()
		})

func _broadcast_state() -> void:
	var payload := {
		"type": "SYNC_STATE",
		"phase": current_phase,
		"dealer": dealer_peer,
		"turn": turn_peer,
		"scores": scores,
		"round_points": round_points,
		"hands": hands,
		"batteries": batteries,
		"nest_count": nest.size(),
		"high_bid": high_bid,
		"high_bidder": high_bidder,
		"trump": trump_suit,
		"trick": current_trick,
		"round_summary": last_round_summary
	}
	RookNet.send_state(payload)
	state_updated.emit()

func apply_remote_state(data: Dictionary) -> void:
	current_phase = int(data["phase"]) as Phase
	dealer_peer = int(data["dealer"])
	turn_peer = int(data["turn"])
	scores = [int(data["scores"][0]), int(data["scores"][1])]
	round_points = [int(data["round_points"][0]), int(data["round_points"][1])]
	hands = data["hands"]
	batteries = data["batteries"]
	high_bid = int(data["high_bid"])
	high_bidder = int(data["high_bidder"])
	trump_suit = str(data["trump"])
	
	current_trick = []
	for item in data["trick"]:
		var d: Dictionary = item
		d["peer"] = int(d["peer"])
		d["slot"] = int(d["slot"])
		d["card"]["rank"] = int(d["card"]["rank"])
		current_trick.append(d)
	
	last_round_summary = data.get("round_summary", {})
	state_updated.emit()

# ------------------------------------------------------------------ computer player

## Is it the computer's move (player 1) right now?
func _bot_to_move() -> bool:
	match current_phase:
		Phase.BIDDING:
			return turn_peer == 1
		Phase.NEST_EXCHANGE, Phase.TRUMP_SELECT:
			return high_bidder == 1
		Phase.PLAYING:
			return turn_peer == 1 and current_trick.size() < 2
	return false

func _bot_step() -> void:
	if not vs_bot or _bot_busy or not _bot_to_move():
		return
	_bot_busy = true
	await get_tree().create_timer(bot_delay).timeout
	_bot_busy = false
	if not vs_bot or not _bot_to_move():
		return
	match current_phase:
		Phase.BIDDING:
			submit_bid(1, RookBot.choose_bid(1))
		Phase.NEST_EXCHANGE:
			discard_to_nest(1, RookBot.choose_nest_discards(1))
		Phase.TRUMP_SELECT:
			select_trump(1, RookBot.choose_trump(1))
		Phase.PLAYING:
			var pl: Dictionary = RookBot.choose_play(1)
			if not pl.is_empty():
				play_card(1, pl.source, pl.index)