class_name CribBot
## A simple computer player, used by "Play on this phone" and by the tests.

## Pick the 2 cards to throw into the crib: keep the 4 that score best on
## average over every possible starter, nudged by what the throw gives the crib.
static func choose_discard(hand: Array, is_dealer: bool) -> Array:
	var unseen: Array = []
	for c in 52:
		if not hand.has(c):
			unseen.append(c)
	var best: Array = [hand[0], hand[1]]
	var best_score := -1000.0
	for i in hand.size():
		for j in range(i + 1, hand.size()):
			var keep: Array = []
			for k in hand.size():
				if k != i and k != j:
					keep.append(hand[k])
			var total := 0
			for s in unseen:
				total += CribScore.score_hand(keep, s, false).total
			var avg := float(total) / unseen.size()
			var throw_val := _throw_value(hand[i], hand[j])
			var sc := avg + (throw_val if is_dealer else -throw_val)
			if sc > best_score:
				best_score = sc
				best = [hand[i], hand[j]]
	return best

static func _throw_value(a: int, b: int) -> float:
	var v := 0.0
	if CribScore.value(a) + CribScore.value(b) == 15:
		v += 2.0
	if CribScore.rank(a) == CribScore.rank(b):
		v += 2.0
	if absi(CribScore.rank(a) - CribScore.rank(b)) == 1:
		v += 0.5
	for c in [a, b]:
		if CribScore.rank(c) == 5:
			v += 1.0
	return v

## Pick a card to peg, or -1 if none fits under 31.
static func choose_play(hand: Array, pile: Array, count: int) -> int:
	var best := -1
	var best_score := -1000.0
	for c in hand:
		var nc: int = count + CribScore.value(c)
		if nc > 31:
			continue
		var p2: Array = pile.duplicate()
		p2.append(c)
		var sc := CribScore.peg_points(p2) * 10.0
		if nc == 5 or nc == 21:
			sc -= 3.0        # a ten card makes 15 or 31 for the other player
		if count == 0 and CribScore.rank(c) == 5:
			sc -= 4.0        # leading a 5 invites a fifteen
		sc += CribScore.value(c) * 0.1   # shed high cards, keep low ones for later
		if sc > best_score:
			best_score = sc
			best = c
	return best
