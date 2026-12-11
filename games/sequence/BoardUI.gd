extends Control

@onready var turn_label: Label = $MarginContainer/VBoxContainer/TopBar/TurnLabel
@onready var score_label: Label = $MarginContainer/VBoxContainer/TopBar/ScoreLabel
@onready var board_viewport: Control = $MarginContainer/VBoxContainer/BoardViewport
@onready var board_grid: GridContainer = $MarginContainer/VBoxContainer/BoardViewport/BoardGrid
@onready var status_label: Label = $MarginContainer/VBoxContainer/StatusLabel
@onready var swap_btn: Button = $MarginContainer/VBoxContainer/SwapButton
@onready var hand_container: HBoxContainer = $MarginContainer/VBoxContainer/HandContainer
@onready var reconnect_overlay: Control = $ReconnectOverlay
@onready var reconnect_label: Label = $ReconnectOverlay/CenterContainer/VBoxContainer/ReconnectLabel
@onready var leave_btn: Button = $ReconnectOverlay/CenterContainer/VBoxContainer/LeaveButton

const HAND_CARD_SIZE := Vector2(76, 95)

var show_all_btn: Button
var game_over_overlay: PanelContainer
var winner_label: Label

var board_cells: Array = []
var latest_chips: Array = []
var latest_locked: Array = []
var local_hand: Array = []
var selected_card: String = ""
var show_all_active := false
var current_turn: int = 1

var local_player_id: int:
	get:
		return 1 if SeqNet.is_host else 2

func _ready() -> void:
	# Force MarginContainer and VBoxContainer to fill the entire portrait screen
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var margin: MarginContainer = $MarginContainer
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vbox: VBoxContainer = $MarginContainer/VBoxContainer
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)

	board_grid.columns = SeqGame.GRID_SIZE
	board_grid.add_theme_constant_override("h_separation", 2)
	board_grid.add_theme_constant_override("v_separation", 2)

	_setup_extra_controls()
	_build_board_cells()

	SeqGame.board_updated.connect(_on_board_updated)
	SeqGame.hand_updated.connect(_on_hand_updated)
	SeqGame.move_rejected.connect(_on_move_rejected)
	SeqGame.game_over.connect(_on_game_over)
	SeqNet.connection_status_changed.connect(_on_network_status_changed)

	swap_btn.pressed.connect(_on_swap_button_pressed)
	leave_btn.pressed.connect(_on_leave_pressed)

	swap_btn.visible = false
	reconnect_overlay.visible = not SeqNet.is_connected and not SeqGame.vs_bot

	# Show whatever state we already have. On the guest phone the deal can
	# arrive before this screen opens; SeqNet keeps it in SeqGame for us.
	if not SeqGame.chips.is_empty():
		_on_hand_updated(local_player_id, SeqGame.hands[local_player_id])
		_on_board_updated(SeqGame.chips, SeqGame.scores, SeqGame.current_turn)
	if not SeqNet.is_host:
		SeqNet.request_sync()

func _setup_extra_controls() -> void:
	# 1. Enlarge TopBar labels and "Show All" toggle button
	var top_bar: HBoxContainer = $MarginContainer/VBoxContainer/TopBar
	turn_label.add_theme_font_size_override("font_size", 28)
	score_label.add_theme_font_size_override("font_size", 28)

	show_all_btn = Button.new()
	show_all_btn.text = "Show All"
	show_all_btn.toggle_mode = true
	show_all_btn.custom_minimum_size = Vector2(200, 76)
	show_all_btn.add_theme_font_size_override("font_size", 30)
	show_all_btn.toggled.connect(_on_show_all_toggled)
	top_bar.add_child(show_all_btn)
	top_bar.move_child(show_all_btn, 1)

	var leave := Button.new()
	leave.text = "‹ Leave"
	leave.custom_minimum_size = Vector2(150, 76)
	leave.add_theme_font_size_override("font_size", 28)
	leave.pressed.connect(_on_leave_pressed)
	top_bar.add_child(leave)
	top_bar.move_child(leave, 0)

	# 2. Enlarge StatusLabel and Swap Dead Card button
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 28)

	swap_btn.custom_minimum_size = Vector2(560, 100)
	swap_btn.add_theme_font_size_override("font_size", 32)

	# 3. Enlarge ReconnectOverlay controls to match
	reconnect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reconnect_label.add_theme_font_size_override("font_size", 32)
	leave_btn.custom_minimum_size = Vector2(460, 100)
	leave_btn.add_theme_font_size_override("font_size", 30)

	# 4. Enlarge Game-Over & Rematch Overlay controls
	game_over_overlay = PanelContainer.new()
	game_over_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_over_overlay.visible = false
	add_child(game_over_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_over_overlay.add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 32)
	center.add_child(box)

	winner_label = Label.new()
	winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner_label.add_theme_font_size_override("font_size", 52)
	box.add_child(winner_label)

	var rematch_btn := Button.new()
	rematch_btn.text = "Play Again / Rematch"
	rematch_btn.custom_minimum_size = Vector2(560, 120)
	rematch_btn.add_theme_font_size_override("font_size", 34)
	rematch_btn.pressed.connect(_on_rematch_pressed)
	box.add_child(rematch_btn)

	var exit_btn := Button.new()
	exit_btn.text = "Back to Games"
	exit_btn.custom_minimum_size = Vector2(560, 110)
	exit_btn.add_theme_font_size_override("font_size", 32)
	exit_btn.pressed.connect(_on_leave_pressed)
	box.add_child(exit_btn)

func _build_board_cells() -> void:
	for child in board_grid.get_children():
		child.queue_free()
	board_cells.clear()

	# Calculate square cell size from 720px portrait viewport width minus margins
	var board_px := minf(get_viewport_rect().size.x - 32.0, get_viewport_rect().size.y * 0.62)
	var cell_px := floorf((board_px - 18.0) / float(SeqGame.GRID_SIZE))

	for r in range(SeqGame.GRID_SIZE):
		var row_cells: Array[SeqBoardCell] = []
		for c in range(SeqGame.GRID_SIZE):
			var cell := SeqBoardCell.new()
			cell.custom_minimum_size = Vector2(cell_px, cell_px)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cell.set_card_code(SeqGame.BOARD_LAYOUT[r][c])
			cell.pressed.connect(_on_board_cell_pressed.bind(r, c))
			board_grid.add_child(cell)
			row_cells.append(cell)
		board_cells.append(row_cells)

func _on_show_all_toggled(pressed_state: bool) -> void:
	show_all_active = pressed_state
	SeqFeedback.play_card_select()
	_refresh_board_visuals()

func _on_board_updated(grid_state: Array, scores: Dictionary, turn: int) -> void:
	latest_chips = grid_state
	latest_locked = SeqGame.locked_cells
	current_turn = turn
	swap_btn.visible = false
	game_over_overlay.visible = false

	var is_my_turn := (current_turn == local_player_id)
	var them := "COMPUTER" if SeqGame.vs_bot else "OPPONENT"
	turn_label.text = "YOUR TURN" if is_my_turn else them
	if SeqGame.vs_bot:
		score_label.text = "You: %d | CPU: %d" % [scores[1], scores[2]]
	else:
		score_label.text = "P1: %d | P2: %d" % [scores[1], scores[2]]

	if is_my_turn:
		status_label.text = "Tap a card in hand, then tap a green space."
	else:
		status_label.text = "The computer is thinking..." if SeqGame.vs_bot else "Waiting for opponent..."

	_refresh_board_visuals()

func _on_hand_updated(player_id: int, hand: Array) -> void:
	if player_id != local_player_id:
		return
	local_hand = hand.duplicate()
	if not local_hand.has(selected_card):
		selected_card = ""
	swap_btn.visible = false
	_rebuild_hand_buttons()
	_refresh_board_visuals()

func _on_move_rejected(player_id: int, reason: String) -> void:
	if player_id == local_player_id:
		status_label.text = reason

func _on_game_over(winner_id: int) -> void:
	turn_label.text = "GAME OVER"
	winner_label.text = "YOU WIN!" if winner_id == local_player_id else ("COMPUTER WINS!" if SeqGame.vs_bot else "OPPONENT WINS!")
	game_over_overlay.visible = true

func _on_rematch_pressed() -> void:
	winner_label.text = "Starting Rematch..."
	SeqNet.request_rematch()

func _on_network_status_changed(status_text: String, connected: bool) -> void:
	if SeqGame.vs_bot:
		return
	reconnect_overlay.visible = not connected
	reconnect_label.text = status_text

func _on_leave_pressed() -> void:
	SeqNet.cancel_or_leave()
	get_tree().change_scene_to_file("res://hub/Room.tscn")

func _rebuild_hand_buttons() -> void:
	for child in hand_container.get_children():
		child.queue_free()

	for card_code in local_hand:
		var card_btn := TextureButton.new()
		# Was 54x84 (cards drew at about 54x68); 76x95 matches the card art's
		# 4:5 shape, so each card shows about 40% larger. 7 cards still fit.
		card_btn.custom_minimum_size = HAND_CARD_SIZE
		card_btn.ignore_texture_size = true
		card_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		if SeqAssets.textures.has(card_code):
			card_btn.texture_normal = SeqAssets.textures[card_code]
		card_btn.modulate = Color(1.25, 1.25, 0.75) if card_code == selected_card else Color.WHITE
		card_btn.pressed.connect(_on_hand_card_pressed.bind(card_code))
		hand_container.add_child(card_btn)

func _on_hand_card_pressed(card_code: String) -> void:
	if current_turn != local_player_id:
		status_label.text = "Wait for your turn."
		return

	SeqFeedback.play_card_select()
	selected_card = "" if selected_card == card_code else card_code
	_rebuild_hand_buttons()
	_refresh_board_visuals()
	_update_swap_button_visibility()

func _update_swap_button_visibility() -> void:
	if current_turn != local_player_id or selected_card == "":
		swap_btn.visible = false
		return
	if selected_card in SeqGame.ONE_EYED_JACKS or selected_card in SeqGame.TWO_EYED_JACKS:
		swap_btn.visible = false
		return

	var has_open_space := false
	for r in range(SeqGame.GRID_SIZE):
		for c in range(SeqGame.GRID_SIZE):
			if SeqGame.BOARD_LAYOUT[r][c] == selected_card and int(latest_chips[r][c]) == SeqGame.Chip.EMPTY:
				has_open_space = true
				break
		if has_open_space:
			break

	swap_btn.visible = not has_open_space
	if swap_btn.visible:
		status_label.text = "Dead card! Tap 'Swap Dead Card' to replace."

func _on_swap_button_pressed() -> void:
	if selected_card == "" or current_turn != local_player_id:
		return

	var card_to_swap := selected_card
	selected_card = ""
	swap_btn.visible = false
	_rebuild_hand_buttons()

	if SeqNet.is_host:
		# The original never told the guest about a host's swap; sync so both agree.
		if SeqGame.exchange_dead_card(1, card_to_swap):
			SeqNet.send_sync()
	else:
		SeqNet.send_action({
			"type": "EXCHANGE_DEAD_CARD",
			"card": card_to_swap
		})

func _on_board_cell_pressed(row: int, col: int) -> void:
	if board_viewport.is_dragging:
		return
	if current_turn != local_player_id:
		return
	if selected_card == "":
		status_label.text = "Select a card from your hand first."
		return

	var card_to_play := selected_card
	selected_card = ""
	_rebuild_hand_buttons()

	if SeqNet.is_host:
		if SeqGame.submit_move(1, card_to_play, row, col):
			SeqNet.send_sync()
	else:
		SeqNet.send_action({
			"type": "PLAY_CARD",
			"card": card_to_play,
			"row": row,
			"col": col
		})

func _refresh_board_visuals() -> void:
	if latest_chips.is_empty():
		return

	var opponent_id := 2 if local_player_id == 1 else 1

	for r in range(SeqGame.GRID_SIZE):
		for c in range(SeqGame.GRID_SIZE):
			var cell: SeqBoardCell = board_cells[r][c]
			var chip: int = int(latest_chips[r][c])
			var space_code: String = SeqGame.BOARD_LAYOUT[r][c]
			var is_locked: bool = latest_locked.size() > r and latest_locked[r][c]

			var highlight_mode := 0
			# Priority 1: Selected card valid target (green)
			if current_turn == local_player_id and selected_card != "":
				if _is_valid_target(selected_card, space_code, chip, opponent_id, is_locked):
					highlight_mode = 1
			# Priority 2: "Show All" toggle active (amber highlights for every playable card in hand)
			if highlight_mode == 0 and show_all_active:
				for hand_card in local_hand:
					if _is_valid_target(hand_card, space_code, chip, opponent_id, is_locked):
						highlight_mode = 2
						break

			cell.update_visuals(chip, is_locked, highlight_mode)

func _is_valid_target(card: String, space: String, chip: int, opponent_id: int, is_locked: bool) -> bool:
	if card in SeqGame.ONE_EYED_JACKS:
		return chip == opponent_id and not is_locked
	if card in SeqGame.TWO_EYED_JACKS:
		return chip == SeqGame.Chip.EMPTY
	return space == card and chip == SeqGame.Chip.EMPTY
