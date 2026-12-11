extends Node

var sfx_enabled := true
var haptics_enabled := true

var _player_pool: Array[AudioStreamPlayer] = []
var _prev_scores := { 1: 0, 2: 0 }
var _prev_chip_count := 0
var _prev_turn := -1

var local_player_id: int:
	get:
		return 1 if SeqNet.is_host else 2

func _ready() -> void:
	for _i in range(4):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_player_pool.append(player)

	SeqGame.board_updated.connect(_on_board_updated)
	SeqGame.move_rejected.connect(_on_move_rejected)
	SeqGame.game_over.connect(_on_game_over)

func play_card_select() -> void:
	_play_sound("SELECT")
	_vibrate(18)

func _on_board_updated(grid_state: Array, scores: Dictionary, turn: int) -> void:
	var current_chips := _count_player_chips(grid_state)
	var p1_score := int(scores.get(1, 0))
	var p2_score := int(scores.get(2, 0))

	# Fresh game / rematch reset
	if current_chips == 0 and p1_score == 0 and p2_score == 0:
		_prev_scores = { 1: 0, 2: 0 }
		_prev_chip_count = 0
		_prev_turn = turn
		if turn == local_player_id:
			_play_sound("TURN")
			_vibrate(40)
		return

	if current_chips < _prev_chip_count:
		_play_sound("REMOVE")
		_vibrate(45)
	elif current_chips > _prev_chip_count:
		_play_sound("PLACE")
		_vibrate(30)

	if p1_score > _prev_scores[1] or p2_score > _prev_scores[2]:
		_play_sound("SEQUENCE")
		_trigger_double_pulse()
	elif turn == local_player_id and _prev_turn != local_player_id:
		_play_sound("TURN")
		_vibrate(45)

	_prev_scores = { 1: p1_score, 2: p2_score }
	_prev_chip_count = current_chips
	_prev_turn = turn

func _on_move_rejected(player_id: int, _reason: String) -> void:
	if player_id == local_player_id:
		_play_sound("ERROR")
		_vibrate(85)

func _on_game_over(winner_id: int) -> void:
	if winner_id == local_player_id:
		_play_sound("VICTORY")
		_trigger_victory_pattern()
	else:
		_vibrate(120)

func _play_sound(key: String) -> void:
	if not sfx_enabled or not SeqAssets.sounds.has(key):
		return
	var stream: AudioStreamWAV = SeqAssets.sounds[key]
	for p in _player_pool:
		if not p.playing:
			p.stream = stream
			p.play()
			return
	_player_pool[0].stream = stream
	_player_pool[0].play()

func _vibrate(duration_ms: int) -> void:
	if haptics_enabled:
		Input.vibrate_handheld(duration_ms)

func _trigger_double_pulse() -> void:
	if not haptics_enabled:
		return
	Input.vibrate_handheld(70)
	await get_tree().create_timer(0.14).timeout
	Input.vibrate_handheld(110)

func _trigger_victory_pattern() -> void:
	if not haptics_enabled:
		return
	# Was `Array[int] = Array()`, which Godot 4.7 rejects (untyped into typed array).
	var durations: Array[int] = [80, 80, 180]
	for ms in durations:
		Input.vibrate_handheld(ms)
		await get_tree().create_timer(0.15).timeout

func _count_player_chips(grid_state: Array) -> int:
	var count := 0
	for row in grid_state:
		for cell in row:
			var val := int(cell)
			if val == SeqGame.Chip.PLAYER_1 or val == SeqGame.Chip.PLAYER_2:
				count += 1
	return count
