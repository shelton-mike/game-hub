class_name CribScore
## Cribbage rules that don't depend on game state: card values, pegging points
## and counting a hand. A card is an int 0..51: suit = card / 13, rank = card % 13 + 1
## (1 = ace, 11 = jack, 12 = queen, 13 = king).

const RANKS := ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUIT_NAMES := ["spades", "hearts", "diamonds", "clubs"]

static func rank(c: int) -> int:
	return c % 13 + 1

static func suit(c: int) -> int:
	return floori(c / 13.0)

static func value(c: int) -> int:
	return mini(rank(c), 10)

static func is_red(c: int) -> bool:
	var s := suit(c)
	return s == 1 or s == 2

static func name(c: int) -> String:
	return RANKS[rank(c)]

## Points for the card just added to the end of `pile` (the cards played since
## the count last went back to zero). Returns [[label, points], ...].
static func peg_items(pile: Array) -> Array:
	var out: Array = []
	var count := 0
	for c in pile:
		count += value(c)
	if count == 15:
		out.append(["fifteen", 2])
	elif count == 31:
		out.append(["thirty-one", 2])
	# Pairs: same rank at the end of the pile.
	var n := pile.size()
	var same := 1
	while same < n and rank(pile[n - 1 - same]) == rank(pile[n - 1]):
		same += 1
	match same:
		2: out.append(["a pair", 2])
		3: out.append(["three of a kind", 6])
		4: out.append(["four of a kind", 12])
	# Runs: the longest tail of 3+ cards whose ranks are all different and consecutive.
	for k in range(n, 2, -1):
		var ranks: Array = []
		for i in range(n - k, n):
			ranks.append(rank(pile[i]))
		ranks.sort()
		var ok := true
		for i in range(1, k):
			if ranks[i] != ranks[i - 1] + 1:
				ok = false
				break
		if ok:
			out.append(["a run of %d" % k, k])
			break
	return out

static func peg_points(pile: Array) -> int:
	var t := 0
	for it in peg_items(pile):
		t += it[1]
	return t

## Count a hand of 4 cards plus the starter. Returns {total, items: [[label, points]]}.
static func score_hand(hand: Array, starter: int, is_crib: bool) -> Dictionary:
	var cards: Array = hand.duplicate()
	if starter >= 0:
		cards.append(starter)
	var items: Array = []
	var n := cards.size()

	var fifteens := 0
	for mask in range(1, 1 << n):
		var s := 0
		for i in n:
			if mask & (1 << i):
				s += value(cards[i])
		if s == 15:
			fifteens += 1
	if fifteens > 0:
		items.append(["Fifteen ×%d" % fifteens if fifteens > 1 else "Fifteen", fifteens * 2])

	var counts := []
	counts.resize(15)
	counts.fill(0)
	for c in cards:
		counts[rank(c)] += 1

	# Runs, worked out before pairs so a double run can be named as one thing.
	var run_len := 0
	var run_ways := 1
	var r := 1
	while r <= 13:
		if counts[r] > 0:
			var start := r
			var ways := 1
			while r <= 13 and counts[r] > 0:
				ways *= counts[r]
				r += 1
			if r - start >= 3:
				run_len = r - start
				run_ways = ways
		else:
			r += 1

	var pairs := 0
	for k in range(1, 14):
		pairs += counts[k] * (counts[k] - 1) / 2
	if pairs > 0:
		var label := "Pair"
		if pairs == 3 and _max_count(counts) == 3:
			label = "Three of a kind"
		elif pairs == 6:
			label = "Four of a kind"
		elif pairs > 1:
			label = "%d pairs" % pairs
		items.append([label, pairs * 2])

	if run_len > 0:
		var rl := "Run of %d" % run_len
		if run_ways > 1:
			rl = "%d runs of %d" % [run_ways, run_len]
		items.append([rl, run_len * run_ways])

	if hand.size() == 4:
		var s0 := suit(hand[0])
		var flush := true
		for c in hand:
			if suit(c) != s0:
				flush = false
		if flush:
			var with_starter := starter >= 0 and suit(starter) == s0
			if with_starter:
				items.append(["Flush", 5])
			elif not is_crib:
				items.append(["Flush", 4])
		if starter >= 0:
			for c in hand:
				if rank(c) == 11 and suit(c) == suit(starter):
					items.append(["Nobs", 1])

	var total := 0
	for it in items:
		total += it[1]
	return {"total": total, "items": items}

static func _max_count(counts: Array) -> int:
	var m := 0
	for c in counts:
		m = maxi(m, c)
	return m
