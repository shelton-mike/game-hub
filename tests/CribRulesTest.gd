extends Node
## Headless check of the cribbage rules: known hands and pegging scores, then
## many full computer-vs-computer games through CribGame to check that every
## game finishes. Run:  godot --headless res://tests/CribRulesTest.tscn
var fails := 0
const GAMES := 30

func c(r: int, s: int) -> int:
	return s * 13 + r - 1      # suits: 0 spades, 1 hearts, 2 diamonds, 3 clubs

func check(what: String, got, want) -> void:
	if got == want:
		print("ok   ", what, " = ", got)
	else:
		print("FAIL ", what, " = ", got, " (want ", want, ")")
		fails += 1

func _ready() -> void:
	var S := CribScore
	check("29 hand", S.score_hand([c(5, 3), c(5, 2), c(5, 1), c(11, 0)], c(5, 0), false).total, 29)
	check("A234 hearts flush", S.score_hand([c(1, 1), c(2, 1), c(3, 1), c(4, 1)], c(13, 3), false).total, 12)
	check("A234 hearts in crib", S.score_hand([c(1, 1), c(2, 1), c(3, 1), c(4, 1)], c(13, 3), true).total, 8)
	check("5-card flush in crib", S.score_hand([c(1, 1), c(3, 1), c(7, 1), c(9, 1)], c(12, 1), true).total, 5)
	check("4556 + K", S.score_hand([c(4, 0), c(5, 1), c(5, 2), c(6, 3)], c(13, 0), false).total, 16)
	check("3-4-5-5-5 triple run", S.score_hand([c(3, 0), c(4, 1), c(5, 2), c(5, 3)], c(5, 0), false).total, 17)
	check("nineteen hand", S.score_hand([c(2, 0), c(4, 1), c(6, 2), c(8, 3)], c(13, 1), false).total, 0)
	check("nobs", S.score_hand([c(11, 2), c(1, 0), c(3, 1), c(7, 3)], c(9, 2), false).total, 1)
	check("peg fifteen", S.peg_points([c(5, 0), c(13, 1)]), 2)
	check("peg three of a kind", S.peg_points([c(4, 0), c(4, 1), c(4, 2)]), 6)
	check("peg run out of order", S.peg_points([c(3, 0), c(5, 1), c(4, 2)]), 3)
	check("peg 31", S.peg_points([c(10, 0), c(11, 1), c(12, 2), c(1, 3)]), 2)
	check("peg run broken by pair", S.peg_points([c(3, 0), c(4, 1), c(4, 2), c(5, 3)]), 0)
	check("peg 15 + run", S.peg_points([c(4, 0), c(6, 1), c(5, 2)]), 5)

	# Full games, both players driven by the computer player.
	var g := CribGame
	g.is_host = true
	g.vs_bot = false
	var hands_total := 0
	var finished := 0
	var t0 := Time.get_ticks_msec()
	for game in GAMES:
		g.names = ["A", "B"]
		g.start_new_match()
		var steps := 0
		while g.phase != g.Phase.GAME_OVER and steps < 5000:
			steps += 1
			match g.phase:
				g.Phase.DISCARD:
					for p in 2:
						if not g.discarded[p]:
							g.discard(p, CribBot.choose_discard(g.hands[p], g.dealer == p))
				g.Phase.PEGGING:
					var p := g.turn
					var card := CribBot.choose_play(g.hands[p], g.pile, g.count)
					if card < 0:
						print("FAIL stuck: player %d can't play, count %d" % [p, g.count])
						fails += 1
						break
					g.play(p, card)
				g.Phase.SHOW:
					g.next_hand(0)
					g.next_hand(1)
			if g.scores[0] > 121 or g.scores[1] > 121:
				print("FAIL score over 121")
				fails += 1
		if g.phase == g.Phase.GAME_OVER and g.scores[g.winner] == 121:
			finished += 1
		hands_total += g.hand_no
		print("game %d: %d-%d in %d hands (%d ms)" % [game, g.scores[0], g.scores[1], g.hand_no, Time.get_ticks_msec() - t0])
	check("games finished", finished, GAMES)
	print("average hands per game: %.1f" % (hands_total / float(GAMES)))
	print("RESULT ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails > 0 else 0)
