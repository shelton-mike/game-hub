class_name RookBot
## The computer player for Rook Over the Top. Simple card-player rules:
## bid by hand strength, keep its best suit as trump, bury low non-scoring cards
## in the nest, win tricks that have points as cheaply as it can, and throw
## away low cards when it can't win.

## Every card this player can see and use: hand plus face-up battery cards.
static func known_cards(p: int) -> Array:
	var out: Array = RookGame.hands[p].duplicate()
	for slot in RookGame.batteries[p]:
		if slot["up"] != null:
			out.append(slot["up"])
	return out

## A rough strength score for the cards p can see.
static func strength(p: int) -> float:
	var cards := known_cards(p)
	var s := 0.0
	var per_suit := {}
	for c in cards:
		var r: int = int(c["rank"])
		match r:
			14: s += 8.0
			13: s += 5.0
			12: s += 3.0
			11: s += 1.5
		s += RookGame.get_card_points(c) * 0.4
		per_suit[c["suit"]] = per_suit.get(c["suit"], 0) + 1
	var longest := 0
	for k in per_suit:
		longest = maxi(longest, per_suit[k])
	return s + longest * 3.0

## The highest bid p is willing to make (multiple of 5; below 50 means "pass").
static func max_bid(p: int) -> int:
	var b := int(round((20.0 + strength(p) * 0.7) / 5.0)) * 5
	return clampi(b, 0, 100)

## The bid to make now: the smallest valid raise if it's within reach, else 0 (pass).
static func choose_bid(p: int) -> int:
	var g := RookGame
	var min_valid: int = maxi(50, g.high_bid + 5)
	if min_valid <= mini(max_bid(p), 100):
		return min_valid
	return 0

## The suit with the most length and high cards.
static func best_suit(cards: Array) -> String:
	var best := "RED"
	var best_score := -1.0
	for s in RookGame.SUITS:
		var sc := 0.0
		for c in cards:
			if c["suit"] == s:
				sc += 3.0 + int(c["rank"]) / 5.0
		if sc > best_score:
			best_score = sc
			best = s
	return best

## After taking the nest: keep trump and scoring cards, bury the 4 weakest.
static func choose_nest_discards(p: int) -> Array:
	var trump := best_suit(known_cards(p))
	var hand: Array = RookGame.hands[p].duplicate()
	hand.sort_custom(func(a, b): return _keep_value(a, trump) < _keep_value(b, trump))
	var ids: Array = []
	for i in 4:
		ids.append(hand[i]["id"])
	return ids

static func _keep_value(c: Dictionary, trump: String) -> float:
	var v := float(c["rank"])
	if c["suit"] == trump:
		v += 100.0
	if RookGame.get_card_points(c) > 0:
		v += 50.0           # points in the nest go to whoever takes the last trick
	return v

static func choose_trump(p: int) -> String:
	return best_suit(known_cards(p))

## Every card p may play now: [{source, index, card}].
static func legal_plays(p: int) -> Array:
	var g := RookGame
	var out: Array = []
	for i in g.hands[p].size():
		if g.can_play_card(p, g.hands[p][i]):
			out.append({"source": "hand", "index": i, "card": g.hands[p][i]})
	for i in g.batteries[p].size():
		var up = g.batteries[p][i]["up"]
		if up != null and g.can_play_card(p, up):
			out.append({"source": "battery", "index": i, "card": up})
	return out

## How much we'd hate to give this card away (higher = keep it).
static func _cost(c: Dictionary) -> float:
	var v := float(c["rank"])
	if RookGame.get_card_points(c) > 0:
		v += 20.0
	if c["suit"] == RookGame.trump_suit:
		v += 30.0
	return v

static func choose_play(p: int) -> Dictionary:
	var g := RookGame
	var plays := legal_plays(p)
	if plays.is_empty():
		return {}
	# Battery cards break ties: playing one turns up the card underneath.
	var bias := func(pl: Dictionary) -> float: return -0.3 if pl.source == "battery" else 0.0

	if g.current_trick.is_empty():
		# Lead: a top card of a side suit if we have one, otherwise our cheapest card.
		var best := {}
		var best_score := -INF
		for pl in plays:
			var c: Dictionary = pl.card
			var sc := 0.0
			if c["suit"] != g.trump_suit and int(c["rank"]) >= 13:
				sc = 100.0 + int(c["rank"])
			else:
				sc = -_cost(c)
			sc -= bias.call(pl)
			if sc > best_score:
				best_score = sc
				best = pl
		return best

	var led: Dictionary = g.current_trick[0]["card"]
	var trick_pts: int = g.get_card_points(led)
	var winners: Array = []
	for pl in plays:
		if g._beats(pl.card, led, g.lead_suit, g.trump_suit):
			winners.append(pl)
	if not winners.is_empty():
		# Win cheaply: same suit before trump, lowest rank first.
		winners.sort_custom(func(a, b):
			var ta: int = 1 if a.card["suit"] == g.trump_suit and led["suit"] != g.trump_suit else 0
			var tb: int = 1 if b.card["suit"] == g.trump_suit and led["suit"] != g.trump_suit else 0
			if ta != tb:
				return ta < tb
			return int(a.card["rank"]) < int(b.card["rank"]))
		var w: Dictionary = winners[0]
		var trumping: bool = w.card["suit"] == g.trump_suit and led["suit"] != g.trump_suit
		# Spend a trump only when the trick is worth points (or our winner scores too).
		if not trumping or trick_pts > 0 or g.get_card_points(w.card) > 0:
			return w
	# Can't (or won't) win: throw the cheapest card.
	var dump: Dictionary = plays[0]
	for pl in plays:
		if _cost(pl.card) + bias.call(pl) < _cost(dump.card) + bias.call(dump):
			dump = pl
	return dump
