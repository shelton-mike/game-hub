extends Node

signal board_updated(grid_state: Array, scores: Dictionary, current_turn: int)
signal hand_updated(player_id: int, hand: Array)
signal game_over(winner_id: int)
signal move_rejected(player_id: int, reason: String)

const GRID_SIZE := 10
const HAND_SIZE := 7
const SEQUENCES_TO_WIN := 2

enum Chip { EMPTY = 0, PLAYER_1 = 1, PLAYER_2 = 2, CORNER = 3 }

const BOARD_LAYOUT := [
	["FREE", "2S", "3S", "4S", "5S", "6S", "7S", "8S", "9S", "FREE"],
	["6C", "5C", "4C", "3C", "2C", "AH", "KH", "QH", "10H", "10S"],
	["7C", "AS", "2D", "3D", "4D", "5D", "6D", "7D", "9H", "QS"],
	["8C", "KS", "6C", "5C", "4C", "3C", "2C", "8D", "8H", "KS"],
	["9C", "QS", "7C", "6H", "5H", "4H", "AH", "9D", "7H", "AS"],
	["10C", "10S", "8C", "7H", "2H", "3H", "KH", "10D", "6H", "2D"],
	["QC", "9S", "9C", "8H", "9H", "10H", "QH", "QD", "5H", "3D"],
	["KC", "8S", "10C", "QC", "KC", "AC", "AD", "KD", "4H", "4D"],
	["AC", "7S", "6S", "5S", "4S", "3S", "2S", "2H", "3H", "5D"],
	["FREE", "AD", "KD", "QD", "10D", "9D", "8D", "7D", "6D", "FREE"]
]

const TWO_EYED_JACKS := ["JD", "JC"]
const ONE_EYED_JACKS := ["JH", "JS"]

var chips: Array = []
var locked_cells: Array = []
var deck: Array[String] = []
var hands := { 1: [], 2: [] }
var scores := { 1: 0, 2: 0 }
var current_turn := 1
var match_active := false
var dead_card_exchanged_this_turn := false
var vs_bot := false          # one phone against the computer (the computer is player 2)
var bot_delay := 1.1
var _bot_busy := false

func _ready() -> void:
	board_updated.connect(func(_g, _s, _t): _bot_step())

func start_new_game() -> void:
	chips.clear()
	locked_cells.clear()
	scores = { 1: 0, 2: 0 }
	current_turn = 1
	match_active = true
	dead_card_exchanged_this_turn = false

	for r in range(GRID_SIZE):
		var chip_row: Array[int] = []
		var lock_row: Array[bool] = []
		for c in range(GRID_SIZE):
			if BOARD_LAYOUT[r][c] == "FREE":
				chip_row.append(Chip.CORNER)
			else:
				chip_row.append(Chip.EMPTY)
			lock_row.append(false)
		chips.append(chip_row)
		locked_cells.append(lock_row)

	_build_and_shuffle_deck()
	hands[1] = _draw_cards(HAND_SIZE)
	hands[2] = _draw_cards(HAND_SIZE)

	emit_signal("hand_updated", 1, hands[1])
	emit_signal("hand_updated", 2, hands[2])
	emit_signal("board_updated", chips, scores, current_turn)

func _build_and_shuffle_deck() -> void:
	deck.clear()
	var suits := ["S", "H", "D", "C"]
	var ranks := ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
	for _copy in range(2):
		for s in suits:
			for r in ranks:
				deck.append(r + s)
	deck.shuffle()

func _draw_cards(count: int) -> Array[String]:
	var drawn: Array[String] = []
	for _i in range(count):
		if deck.is_empty():
			break
		drawn.append(deck.pop_back())
	return drawn

func submit_move(player_id: int, card: String, row: int, col: int) -> bool:
	if not match_active:
		return false
	if player_id != current_turn:
		emit_signal("move_rejected", player_id, "Not your turn.")
		return false
	if not hands[player_id].has(card):
		emit_signal("move_rejected", player_id, "Card not in hand.")
		return false
	if row < 0 or row >= GRID_SIZE or col < 0 or col >= GRID_SIZE:
		emit_signal("move_rejected", player_id, "Out of bounds.")
		return false

	var target_space: String = BOARD_LAYOUT[row][col]
	var current_chip: int = chips[row][col]

	# 1. One-Eyed Jack: remove unlocked opponent chip
	if card in ONE_EYED_JACKS:
		var opponent := 2 if player_id == 1 else 1
		if current_chip != opponent:
			emit_signal("move_rejected", player_id, "Must target an opponent's chip.")
			return false
		if locked_cells[row][col]:
			emit_signal("move_rejected", player_id, "Cannot remove a chip from a completed sequence.")
			return false
		chips[row][col] = Chip.EMPTY

	# 2. Two-Eyed Jack: wild placement on any empty non-corner space
	elif card in TWO_EYED_JACKS:
		if current_chip != Chip.EMPTY:
			emit_signal("move_rejected", player_id, "Space is already occupied.")
			return false
		chips[row][col] = player_id

	# 3. Standard Card: must match board space and be empty
	else:
		if target_space != card:
			emit_signal("move_rejected", player_id, "Card does not match board space.")
			return false
		if current_chip != Chip.EMPTY:
			emit_signal("move_rejected", player_id, "Space is already occupied.")
			return false
		chips[row][col] = player_id

	hands[player_id].erase(card)
	if not deck.is_empty():
		hands[player_id].append(deck.pop_back())

	var new_sequences := _detect_new_sequences(player_id)
	scores[player_id] += new_sequences

	emit_signal("hand_updated", player_id, hands[player_id])

	if scores[player_id] >= SEQUENCES_TO_WIN:
		match_active = false
		emit_signal("board_updated", chips, scores, current_turn)
		emit_signal("game_over", player_id)
		return true

	dead_card_exchanged_this_turn = false
	current_turn = 2 if player_id == 1 else 1
	emit_signal("board_updated", chips, scores, current_turn)
	return true

func _detect_new_sequences(player_id: int) -> int:
	var found := 0
	var directions: Array[Vector2i] = [
		Vector2i(0, 1),   # Horizontal
		Vector2i(1, 0),   # Vertical
		Vector2i(1, 1),   # Diagonal down-right
		Vector2i(1, -1)   # Diagonal down-left
	]

	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			for dir in directions:
				var line_coords: Array[Vector2i] = []
				var locked_overlap := 0
				var valid := true

				for step in range(5):
					var nr := r + dir.x * step
					var nc := c + dir.y * step
					if nr < 0 or nr >= GRID_SIZE or nc < 0 or nc >= GRID_SIZE:
						valid = false
						break

					var cell_chip: int = chips[nr][nc]
					if cell_chip != player_id and cell_chip != Chip.CORNER:
						valid = false
						break

					if locked_cells[nr][nc]:
						locked_overlap += 1

					line_coords.append(Vector2i(nr, nc))

				if valid and locked_overlap <= 1:
					found += 1
					for coord in line_coords:
						if chips[coord.x][coord.y] != Chip.CORNER:
							locked_cells[coord.x][coord.y] = true

	return found

func is_dead_card(card: String) -> bool:
	if card in ONE_EYED_JACKS or card in TWO_EYED_JACKS:
		return false
	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			if BOARD_LAYOUT[r][c] == card and chips[r][c] == Chip.EMPTY:
				return false
	return true

func exchange_dead_card(player_id: int, card: String) -> bool:
	if not match_active:
		return false
	if player_id != current_turn:
		emit_signal("move_rejected", player_id, "Not your turn.")
		return false
	if dead_card_exchanged_this_turn:
		emit_signal("move_rejected", player_id, "You already exchanged a dead card this turn.")
		return false
	if not hands[player_id].has(card):
		emit_signal("move_rejected", player_id, "Card not in hand.")
		return false
	if not is_dead_card(card):
		emit_signal("move_rejected", player_id, "Card still has an open space on the board.")
		return false
	if deck.is_empty():
		emit_signal("move_rejected", player_id, "Deck is empty; cannot exchange.")
		return false

	dead_card_exchanged_this_turn = true
	hands[player_id].erase(card)
	hands[player_id].append(deck.pop_back())

	emit_signal("hand_updated", player_id, hands[player_id])
	return true

func get_sync_payload_for_player_2() -> String:
	var winner := 0
	if not match_active:
		if scores[1] >= SEQUENCES_TO_WIN:
			winner = 1
		elif scores[2] >= SEQUENCES_TO_WIN:
			winner = 2

	var data := {
		"type": "FULL_SYNC",
		"chips": chips,
		"locked": locked_cells,
		"hand": hands[2],
		"scores": scores,
		"turn": current_turn,
		"winner": winner
	}
	return JSON.stringify(data)

## Skip a turn when a player has no legal move at all (only possible late in a
## game once the deck has run out).
func pass_turn(player_id: int) -> void:
	if not match_active or player_id != current_turn:
		return
	dead_card_exchanged_this_turn = false
	current_turn = 2 if player_id == 1 else 1
	emit_signal("board_updated", chips, scores, current_turn)

# ------------------------------------------------------------------ computer player

func _bot_step() -> void:
	if not vs_bot or not match_active or current_turn != 2 or _bot_busy:
		return
	_bot_busy = true
	await get_tree().create_timer(bot_delay).timeout
	_bot_busy = false
	if not vs_bot or not match_active or current_turn != 2:
		return
	if not SeqBot.take_turn(2):
		pass_turn(2)