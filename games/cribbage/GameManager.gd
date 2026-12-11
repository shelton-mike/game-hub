extends Node
## Cribbage game state (autoload "CribGame"). The host phone runs the rules and
## sends the state to the guest after every change; the guest only sends actions.
## Player 0 is the host, player 1 the guest (or the computer on one phone).

signal state_changed

enum Phase { WAITING, DISCARD, PEGGING, SHOW, GAME_OVER }
const WIN := 121
const BOT_DELAY := 0.9

var is_host := true
var vs_bot := false
var me := 0                    # which player this phone is

var phase: int = Phase.WAITING
var names: Array = ["", ""]
var dealer := 0
var hand_no := 0
var hands: Array = [[], []]    # cards still in each hand
var kept: Array = [[], []]     # the 4 cards each player kept, for the show
var crib: Array = []
var starter := -1
var scores: Array = [0, 0]
var back_pegs: Array = [0, 0]  # score before the last points, for the back peg
var discarded: Array = [false, false]
var turn := 0
var pile: Array = []           # cards played since the count was last reset
var count := 0
var last_player := -1
var said_go: Array = [false, false]
var log_lines: Array = []      # recent events: {p, t}
var show: Dictionary = {}      # the show's counts: {pone: {...}, dealer: {...}, crib: {...}}
var ready_flags: Array = [false, false]
var winner := -1

var _deck: Array = []
var _bot_busy := false

# ------------------------------------------------------------------ match flow

func start_new_match() -> void:
	scores = [0, 0]
	back_pegs = [0, 0]
	winner = -1
	hand_no = 0
	log_lines = []
	dealer = randi() % 2
	_deal()

func _deal() -> void:
	_deck = range(52)
	_deck.shuffle()
	hands = [[], []]
	for i in 6:
		hands[0].append(_deck.pop_back())
		hands[1].append(_deck.pop_back())
	kept = [[], []]
	crib = []
	starter = -1
	discarded = [false, false]
	pile = []
	count = 0
	last_player = -1
	said_go = [false, false]
	show = {}
	ready_flags = [false, false]
	hand_no += 1
	phase = Phase.DISCARD
	turn = 1 - dealer
	_changed()

func pone() -> int:
	return 1 - dealer

## Every move from either phone comes through here on the host.
func apply_action(p: int, d: Dictionary) -> void:
	match str(d.get("type", "")):
		"DISCARD":
			discard(p, _ints(d.get("cards", [])))
		"PLAY":
			play(p, int(d.get("card", -1)))
		"READY":
			next_hand(p)
		"REMATCH":
			if phase == Phase.GAME_OVER:
				start_new_match()

func discard(p: int, cards: Array) -> void:
	if phase != Phase.DISCARD or discarded[p] or cards.size() != 2 or cards[0] == cards[1]:
		return
	for c in cards:
		if not hands[p].has(c):
			return
	for c in cards:
		hands[p].erase(c)
		crib.append(c)
	discarded[p] = true
	if discarded[0] and discarded[1]:
		kept = [hands[0].duplicate(), hands[1].duplicate()]
		starter = _deck.pop_back()
		_log(-1, "Starter: %s" % _card_text(starter))
		if CribScore.rank(starter) == 11:
			_peg(dealer, 2, "his heels")
		if winner < 0:
			phase = Phase.PEGGING
			turn = pone()
			_advance_pegging()
	_changed()

func can_play(p: int) -> bool:
	for c in hands[p]:
		if count + CribScore.value(c) <= 31:
			return true
	return false

func play(p: int, card: int) -> void:
	if phase != Phase.PEGGING or turn != p or not hands[p].has(card):
		return
	if count + CribScore.value(card) > 31:
		return
	hands[p].erase(card)
	pile.append(card)
	count += CribScore.value(card)
	last_player = p
	_log(p, "plays %s (%d)" % [_card_text(card), count])
	for it in CribScore.peg_items(pile):
		_peg(p, it[1], it[0])
	if winner >= 0:
		_changed()
		return
	if count == 31:
		_reset_count()
	turn = 1 - p
	_advance_pegging()
	_changed()

## Skip players who can't play ("Go"), score the go, and move to the show when
## both hands are empty. Stops when someone has a card they can play.
func _advance_pegging() -> void:
	while phase == Phase.PEGGING:
		if hands[0].is_empty() and hands[1].is_empty():
			if count > 0:
				_peg(last_player, 1, "last card")
			if winner < 0:
				_start_show()
			return
		if can_play(turn):
			return
		if not said_go[turn] and not hands[turn].is_empty():
			_log(turn, "Go")
		said_go[turn] = true
		var other := 1 - turn
		if can_play(other):
			turn = other
			return
		# Neither player can play: the last one to play gets 1 for the go.
		if count > 0:
			_peg(last_player, 1, "go")
			if winner >= 0:
				return
		_reset_count()
		turn = 1 - last_player

func _reset_count() -> void:
	pile = []
	count = 0
	said_go = [false, false]

func _start_show() -> void:
	phase = Phase.SHOW
	var p := pone()
	show = {
		"pone": CribScore.score_hand(kept[p], starter, false),
		"dealer": CribScore.score_hand(kept[dealer], starter, false),
		"crib": CribScore.score_hand(crib, starter, true),
	}
	# Pone counts first, then the dealer's hand, then the crib; the first to 121 wins.
	_peg(p, show.pone.total, "hand")
	if winner < 0:
		_peg(dealer, show.dealer.total, "hand")
	if winner < 0:
		_peg(dealer, show.crib.total, "crib")

func next_hand(p: int) -> void:
	if phase != Phase.SHOW:
		return
	ready_flags[p] = true
	if ready_flags[0] and ready_flags[1]:
		dealer = 1 - dealer
		_deal()
	else:
		_changed()

func _peg(p: int, pts: int, why: String) -> void:
	if pts <= 0 or winner >= 0:
		return
	back_pegs[p] = scores[p]
	scores[p] = mini(WIN, scores[p] + pts)
	_log(p, "%s for %d" % [why, pts])
	if scores[p] >= WIN:
		winner = p
		phase = Phase.GAME_OVER
		_log(p, "wins!")

func _log(p: int, text: String) -> void:
	log_lines.append({"p": p, "t": text})
	while log_lines.size() > 8:
		log_lines.pop_front()

func _card_text(c: int) -> String:
	return CribScore.name(c) + ["♠", "♥", "♦", "♣"][CribScore.suit(c)]

# ------------------------------------------------------------------ syncing

func _changed() -> void:
	emit_signal("state_changed")
	if not is_host:
		return
	if vs_bot:
		_bot_step()
	else:
		CribNet.send_state(to_dict(1))

## The state as player `viewer` may see it: the other hand and the crib are
## hidden (sent as -1) until the show.
func to_dict(viewer: int) -> Dictionary:
	var other := 1 - viewer
	var open := phase == Phase.SHOW or phase == Phase.GAME_OVER
	var h: Array = [hands[0].duplicate(), hands[1].duplicate()]
	var k: Array = [kept[0].duplicate(), kept[1].duplicate()]
	var cr: Array = crib.duplicate()
	h[other] = _hidden(h[other].size())
	if not open:
		k[other] = _hidden(k[other].size())
		cr = _hidden(cr.size())
	return {
		"type": "SYNC_STATE", "phase": phase, "names": names, "dealer": dealer,
		"hand_no": hand_no, "hands": h, "kept": k, "crib": cr, "starter": starter,
		"scores": scores, "back_pegs": back_pegs, "discarded": discarded, "turn": turn,
		"pile": pile, "count": count, "last_player": last_player, "said_go": said_go,
		"log": log_lines, "show": show, "ready": ready_flags, "winner": winner,
	}

func _hidden(n: int) -> Array:
	var a: Array = []
	for i in n:
		a.append(-1)
	return a

func apply_remote_state(d: Dictionary) -> void:
	phase = int(d.phase)
	names = d.names
	dealer = int(d.dealer)
	hand_no = int(d.hand_no)
	hands = [_ints(d.hands[0]), _ints(d.hands[1])]
	kept = [_ints(d.kept[0]), _ints(d.kept[1])]
	crib = _ints(d.crib)
	starter = int(d.starter)
	scores = _ints(d.scores)
	back_pegs = _ints(d.back_pegs)
	discarded = d.discarded
	turn = int(d.turn)
	pile = _ints(d.pile)
	count = int(d.count)
	last_player = int(d.last_player)
	said_go = d.said_go
	log_lines = []
	for e in d.log:
		log_lines.append({"p": int(e.p), "t": str(e.t)})
	show = {}
	for key in d.show:
		var s: Dictionary = d.show[key]
		var items: Array = []
		for it in s.items:
			items.append([str(it[0]), int(it[1])])
		show[key] = {"total": int(s.total), "items": items}
	ready_flags = d.ready
	winner = int(d.winner)
	emit_signal("state_changed")

func _ints(a) -> Array:
	var out: Array = []
	if a is Array:
		for v in a:
			out.append(int(v))
	return out

# ------------------------------------------------------------------ computer player

func _bot_step() -> void:
	if _bot_busy or not vs_bot:
		return
	const B := 1
	var needed: bool = (phase == Phase.DISCARD and not discarded[B]) \
		or (phase == Phase.PEGGING and turn == B) \
		or (phase == Phase.SHOW and not ready_flags[B])
	if not needed:
		return
	_bot_busy = true
	await get_tree().create_timer(BOT_DELAY).timeout
	_bot_busy = false
	if not vs_bot:
		return
	match phase:
		Phase.DISCARD:
			if not discarded[B]:
				discard(B, CribBot.choose_discard(hands[B], dealer == B))
		Phase.PEGGING:
			if turn == B:
				var c := CribBot.choose_play(hands[B], pile, count)
				if c >= 0:
					play(B, c)
		Phase.SHOW:
			if not ready_flags[B]:
				next_hand(B)

func stop_bot() -> void:
	vs_bot = false
	phase = Phase.WAITING
