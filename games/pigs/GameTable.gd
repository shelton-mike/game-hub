extends Control

const PigRendererScript = preload("res://games/pigs/PigRenderer.gd")
const SoundFXScript = preload("res://games/pigs/SoundFX.gd")
const HogCallModalScript = preload("res://games/pigs/HogCallModal.gd")

var sfx: PigsSoundFX
var p1_score_label: Label
var p2_score_label: Label
var turn_banner_label: Label
var turn_pot_label: Label
var result_label: Label
var pig1_card: PigsRenderer
var pig2_card: PigsRenderer
var hog_call_btn: Button
var roll_btn: Button
var pass_btn: Button
var game_over_overlay: PanelContainer
var winner_label: Label
var rules_overlay: PanelContainer
var hog_call_modal: PigsHogCallModal
var pigs_still_rolling: int = 0

func _ready() -> void:
	sfx = SoundFXScript.new()
	add_child(sfx)
	_build_ui()
	PigsGame.state_updated.connect(_refresh_ui)
	_refresh_ui()

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.24, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 16)
	vbox.add_child(score_row)
	p1_score_label = _make_score_card(score_row, "PLAYER 1\n0 / 100")
	p2_score_label = _make_score_card(score_row, "PLAYER 2\n0 / 100")

	turn_banner_label = Label.new()
	turn_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn_banner_label.add_theme_font_size_override("font_size", 28)
	turn_banner_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	vbox.add_child(turn_banner_label)

	turn_pot_label = Label.new()
	turn_pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn_pot_label.add_theme_font_size_override("font_size", 42)
	vbox.add_child(turn_pot_label)

	var pigs_row := HBoxContainer.new()
	pigs_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pigs_row.add_theme_constant_override("separation", 18)
	vbox.add_child(pigs_row)

	pig1_card = PigRendererScript.new()
	pig2_card = PigRendererScript.new()
	pig1_card.roll_finished.connect(_on_single_pig_settled)
	pig2_card.roll_finished.connect(_on_single_pig_settled)
	pigs_row.add_child(pig1_card)
	pigs_row.add_child(pig2_card)

	result_label = Label.new()
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.custom_minimum_size = Vector2(0, 72)
	result_label.add_theme_font_size_override("font_size", 26)
	vbox.add_child(result_label)

	hog_call_btn = Button.new()
	hog_call_btn.text = "SOOEE! (HOG CALL)"
	hog_call_btn.custom_minimum_size = Vector2(0, 64)
	hog_call_btn.add_theme_font_size_override("font_size", 24)
	hog_call_btn.modulate = Color(1.0, 0.85, 0.35)
	hog_call_btn.pressed.connect(func(): hog_call_modal.open_modal())
	vbox.add_child(hog_call_btn)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	roll_btn = _make_action_btn(btn_row, "ROLL PIGS", 92, 28, _on_roll_pressed)
	pass_btn = _make_action_btn(btn_row, "PASS & BANK", 92, 26, _on_pass_pressed)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 12)
	vbox.add_child(util_row)

	var lobby_btn := _make_action_btn(util_row, "← Lobby", 56, 20, _on_back_to_lobby_pressed)
	lobby_btn.size_flags_stretch_ratio = 0.45

	var rules_btn := _make_action_btn(util_row, "Scoring & Odds", 56, 20, func(): rules_overlay.visible = true)
	rules_btn.size_flags_stretch_ratio = 0.55

	_build_rules_overlay()
	_build_game_over_overlay()

	hog_call_modal = HogCallModalScript.new()
	add_child(hog_call_modal)
	# The computer waits while you pick a hog call.
	hog_call_modal.visibility_changed.connect(func(): PigsGame.bot_hold = hog_call_modal.visible)
func _make_score_card(parent: Control, initial_text: String) -> Label:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.16, 0.12)
	style.set_corner_radius_all(14)
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var lbl := Label.new()
	lbl.text = initial_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	panel.add_child(lbl)
	return lbl

func _make_action_btn(parent: Control, label: String, height: int, font_sz: int, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, height)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

func _build_rules_overlay() -> void:
	rules_overlay = PanelContainer.new()
	rules_overlay.visible = false
	rules_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.07, 0.95)
	style.set_content_margin_all(36)
	rules_overlay.add_theme_stylebox_override("panel", style)
	add_child(rules_overlay)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	rules_overlay.add_child(v)

	var title := Label.new()
	title.text = "SCORING & SINGLE-PIG ODDS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	v.add_child(title)

	var body := Label.new()
	body.text = (
		"• Side (No Dot) [35.0%] / Side (Dot) [30.2%]\n"
		+ "   Same Side (Sider): 1 pt | Opposite Sides: PIG OUT (0 turn pts)\n\n"
		+ "• Razorback [22.4%]: 5 pts | Double: 20 pts\n"
		+ "• Trotter [8.8%]: 5 pts | Double: 20 pts\n"
		+ "• Snouter [3.0%]: 10 pts | Double: 40 pts\n"
		+ "• Leaning Jowler [0.6%]: 15 pts | Double: 60 pts\n\n"
		+ "• Mixed Combo: Sum of both pigs (e.g., Trotter + Snouter = 15)\n"
		+ "• Oinker (0.5%): Pigs touch — Total score resets to 0!\n"
		+ "• Hog Call (20+ pts): Non-roller guesses roll for a 2x score swing.\n"
		+ "• First player to bank 100 points wins."
	)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	v.add_child(body)

	var close_btn := Button.new()
	close_btn.text = "CLOSE"
	close_btn.custom_minimum_size = Vector2(0, 72)
	close_btn.add_theme_font_size_override("font_size", 24)
	close_btn.pressed.connect(func(): rules_overlay.visible = false)
	v.add_child(close_btn)

func _build_game_over_overlay() -> void:
	game_over_overlay = PanelContainer.new()
	game_over_overlay.visible = false
	game_over_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.12, 0.09, 0.92)
	game_over_overlay.add_theme_stylebox_override("panel", style)
	add_child(game_over_overlay)

	var center := CenterContainer.new()
	game_over_overlay.add_child(center)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 24)
	center.add_child(v)

	winner_label = Label.new()
	winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner_label.add_theme_font_size_override("font_size", 36)
	v.add_child(winner_label)

	var rematch_btn := Button.new()
	rematch_btn.text = "PLAY AGAIN (REMATCH)"
	rematch_btn.custom_minimum_size = Vector2(360, 84)
	rematch_btn.add_theme_font_size_override("font_size", 26)
	rematch_btn.pressed.connect(func(): PigsGame.request_rematch())
	v.add_child(rematch_btn)

	var end_lobby_btn := Button.new()
	end_lobby_btn.text = "BACK TO LOBBY"
	end_lobby_btn.custom_minimum_size = Vector2(360, 76)
	end_lobby_btn.add_theme_font_size_override("font_size", 24)
	end_lobby_btn.pressed.connect(_on_back_to_lobby_pressed)
	v.add_child(end_lobby_btn)

func _on_roll_pressed() -> void:
	Input.vibrate_handheld(45)
	PigsGame.request_roll()

func _on_pass_pressed() -> void:
	Input.vibrate_handheld(30)
	PigsGame.request_pass()

func _on_back_to_lobby_pressed() -> void:
	PigsGame.local_pass_and_play = false
	PigsGame.vs_bot = false
	PigsGame.bot_hold = false
	if has_node("/root/PigsNet"):
		PigsNet.cancel_or_leave()
	get_tree().change_scene_to_file("res://hub/Room.tscn")

func _refresh_ui() -> void:
	var local_idx := PigsGame.get_local_player_index()
	var p1_tag := " (YOU)" if (not PigsGame.local_pass_and_play and local_idx == 0) else ""
	var p2_tag := " (YOU)" if (not PigsGame.local_pass_and_play and local_idx == 1) else ""
	var p1_name := "PLAYER 1%s" % p1_tag
	var p2_name := "PLAYER 2%s" % p2_tag
	if PigsGame.vs_bot:
		p1_name = "YOU"
		p2_name = "COMPUTER"

	p1_score_label.text = "%s\n%d / %d" % [p1_name, PigsGame.scores[0], PigsGame.TARGET_SCORE]
	p2_score_label.text = "%s\n%d / %d" % [p2_name, PigsGame.scores[1], PigsGame.TARGET_SCORE]

	var my_turn := PigsGame.is_my_turn()
	if PigsGame.game_over:
		turn_banner_label.text = "GAME OVER"
	elif PigsGame.vs_bot:
		turn_banner_label.text = "YOUR TURN!" if my_turn else "THE COMPUTER IS ROLLING..."
	elif PigsGame.local_pass_and_play:
		turn_banner_label.text = "PLAYER %d'S TURN" % (PigsGame.current_turn + 1)
	else:
		turn_banner_label.text = "YOUR TURN!" if my_turn else "WAITING FOR PLAYER %d..." % (PigsGame.current_turn + 1)

	turn_pot_label.text = "Turn Pot: %d pts" % PigsGame.turn_points

	var did_roll := PigsGame.last_event_type in ["SCORE", "PIG_OUT", "OINKER", "WIN"]
	if did_roll:
		pigs_still_rolling = 2
		result_label.text = "Rolling pigs..."
		result_label.add_theme_color_override("font_color", Color.WHITE)
		sfx.play_roll()
		pig1_card.set_pose(PigsGame.last_pig_1, PigsGame.POS_NAMES[PigsGame.last_pig_1], true)
		pig2_card.set_pose(PigsGame.last_pig_2, PigsGame.POS_NAMES[PigsGame.last_pig_2], true)
		hog_call_btn.disabled = true
		roll_btn.disabled = true
		pass_btn.disabled = true
		return

	pig1_card.set_pose(PigsGame.last_pig_1, PigsGame.POS_NAMES[PigsGame.last_pig_1], false)
	pig2_card.set_pose(PigsGame.last_pig_2, PigsGame.POS_NAMES[PigsGame.last_pig_2], false)
	_reveal_outcome()

func _on_single_pig_settled() -> void:
	pigs_still_rolling = maxi(0, pigs_still_rolling - 1)
	if pigs_still_rolling == 0:
		_reveal_outcome()

func _reveal_outcome() -> void:
	result_label.text = PigsGame.last_roll_title

	match PigsGame.last_event_type:
		"PIG_OUT", "OINKER":
			result_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.42))
			Input.vibrate_handheld(220)
			sfx.play_pig_out()
		"HOG_CALL":
			result_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
			Input.vibrate_handheld(75)
			sfx.play_score()
		"SCORE":
			result_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
			if PigsGame.last_roll_delta >= 20:
				Input.vibrate_handheld(90)
				sfx.play_double_score()
			else:
				sfx.play_score()
		"BANK":
			result_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
			sfx.play_bank()
		"WIN":
			result_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
			sfx.play_win()
		_:
			result_label.add_theme_color_override("font_color", Color.WHITE)

	var my_turn := PigsGame.is_my_turn()
	hog_call_btn.visible = PigsGame.can_hog_call()
	hog_call_btn.disabled = false
	roll_btn.disabled = not my_turn
	pass_btn.disabled = (not my_turn) or (PigsGame.turn_points <= 0)

	game_over_overlay.visible = PigsGame.game_over
	if PigsGame.game_over:
		var who := "PLAYER %d WINS!" % (PigsGame.winner_index + 1)
		if PigsGame.vs_bot:
			who = "YOU WIN!" if PigsGame.winner_index == 0 else "THE COMPUTER WINS"
		winner_label.text = "%s\nFinal: %d - %d" % [who, PigsGame.scores[0], PigsGame.scores[1]]
