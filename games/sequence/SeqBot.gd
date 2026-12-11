class_name SeqBot
## The computer player for Sequence. It scores every legal move by how much it
## builds its own lines of five and how much it blocks the other player's, and
## saves its jacks unless they're worth spending.

const DIRS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, -1)]
# Value of a five-space window by how many of its spaces would be ours.
const W := [0.0, 1.0, 3.0, 12.0, 60.0, 1000.0]
const TWO_EYED_COST := 40.0   # a wild jack is precious; spend it on something good
const ONE_EYED_COST := 30.0

## How good the space (r, c) is for player p: every line of five through it
## with none of the other player's chips, weighted by how full it would be.
static func line_value(chips: Array, r: int, c: int, p: int) -> float:
	var n: int = SeqGame.GRID_SIZE
	var opp := 3 - p
	var total := 0.0
	for d in DIRS:
		for off in range(-4, 1):
			var cnt := 0
			var ok := true
			for k in 5:
				var rr: int = r + d.x * (off + k)
				var cc: int = c + d.y * (off + k)
				if rr < 0 or rr >= n or cc < 0 or cc >= n:
					ok = false
					break
				var ch := p if (rr == r and cc == c) else int(chips[rr][cc])
				if ch == opp:
					ok = false
					break
				if ch == p or ch == SeqGame.Chip.CORNER:
					cnt += 1
			if ok:
				total += W[cnt]
	return total

## Every legal move for player p: [{card, row, col, score}], best first.
static func moves(p: int) -> Array:
	var g := SeqGame
	var opp := 3 - p
	var out: Array = []
	for card in g.hands[p]:
		for r in g.GRID_SIZE:
			for c in g.GRID_SIZE:
				var chip := int(g.chips[r][c])
				var sc := -INF
				if card in g.ONE_EYED_JACKS:
					if chip == opp and not g.locked_cells[r][c]:
						sc = line_value(g.chips, r, c, opp) * 0.8 - ONE_EYED_COST
				elif chip == g.Chip.EMPTY:
					if card in g.TWO_EYED_JACKS:
						sc = line_value(g.chips, r, c, p) + line_value(g.chips, r, c, opp) * 0.9 - TWO_EYED_COST
					elif g.BOARD_LAYOUT[r][c] == card:
						sc = line_value(g.chips, r, c, p) + line_value(g.chips, r, c, opp) * 0.9
				if sc > -INF:
					out.append({"card": card, "row": r, "col": c, "score": sc + randf() * 0.5})
	out.sort_custom(func(a, b): return a.score > b.score)
	return out

## Take player p's whole turn: swap one dead card if it has one, then play the
## best move. Returns false if it had no legal move at all.
static func take_turn(p: int) -> bool:
	var g := SeqGame
	for card in g.hands[p]:
		if g.is_dead_card(card) and not g.deck.is_empty():
			g.exchange_dead_card(p, card)
			break
	var m := moves(p)
	if m.is_empty():
		return false
	return g.submit_move(p, m[0].card, m[0].row, m[0].col)
