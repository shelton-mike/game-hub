extends Control
## Pass the Pigs table, in the hub's look: a top row (Leave, Scoring), a panel
## per player (name, score, whose turn), the turn pot, the two pigs, the result
## of the last throw, and Roll / Bank.

const PigRendererScript = preload("res://games/pigs/PigRenderer.gd")
const SoundFXScript = preload("res://games/pigs/SoundFX.gd")
const HogCallModalScript = preload("res://games/pigs/HogCallModal.gd")

const GOOD := Color("#8fe3a2")
const BAD := Color("#ff7a7a")

var sfx: PigsSoundFX
var player_panels := {}          # player index -> {style, name, sub, score}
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

func _exit_tree() -> void:
	if PigsGame.state_updated.is_connected(_refresh_ui):
		PigsGame.state_updated.disconnect(_refresh_ui)

## Hub-style button with any base colour.
static func style_button(btn: Button, base: Color, ink: Color) -> void:
	btn.add_theme_stylebox_override("normal", HubUI._box(base))
	btn.add_theme_stylebox_override("hover", HubUI._box(base.lightened(0.08)))
	btn.add_theme_stylebox_override("pressed", HubUI._box(base.darkened(0.15)))
	btn.add_theme_stylebox_override("disabled", HubUI._box(base.darkened(0.35)))
	btn.add_theme_stylebox_override("focus", HubUI._box(Color(0, 0, 0, 0)))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(k, ink)
	btn.add_theme_color_override("font_disabled_color", HubUI.MUTED if ink == HubUI.INK else ink.darkened(0.45))

func _build_ui() -> void:
	HubUI.background(self)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	# Top row: Leave and Scoring.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	vbox.add_child(top)
	var leave := HubUI.button("‹ Leave", false, 64)
	leave.custom_minimum_size.x = 150
	leave.pressed.connect(_on_back_to_lobby_pressed)
	top.add_child(leave)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var rules_btn := HubUI.button("Scoring", false, 64)
	rules_btn.custom_minimum_size.x = 170
	rules_btn.pressed.connect(func(): rules_overlay.visible = true)
	top.add_child(rules_btn)

	# One panel per player; this phone's player on the left.
	var players := HBoxContainer.new()
	players.add_theme_constant_override("separation", 12)
	vbox.add_child(players)
	var first := PigsGame.get_local_player_index() if not PigsGame.local_pass_and_play else 0
	for p in [first, 1 - first]:
		players.add_child(_player_panel(p))

	turn_banner_label = HubUI.label("", 28, HubUI.ACCENT)
	turn_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(turn_banner_label)

	turn_pot_label = HubUI.label("", 44, HubUI.INK)
	turn_pot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(turn_pot_label)

	var pigs_row := HBoxContainer.new()
	pigs_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pigs_row.add_theme_constant_override("separation", 16)
	vbox.add_child(pigs_row)
	pig1_card = PigRendererScript.new()
	pig2_card = PigRendererScript.new()
	pig1_card.roll_finished.connect(_on_single_pig_settled)
	pig2_card.roll_finished.connect(_on_single_pig_settled)
	pigs_row.add_child(pig1_card)
	pigs_row.add_child(pig2_card)

	result_label = HubUI.label("", 27, HubUI.INK)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.custom_minimum_size = Vector2(0, 76)
	result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vbox.add_child(result_label)

	hog_call_btn = HubUI.button("SOOEE! Make a hog call", false, 72)
	style_button(hog_call_btn, Color("#5a3d18"), HubUI.ACCENT)
	hog_call_btn.pressed.connect(func(): hog_call_modal.open_modal())
	vbox.add_child(hog_call_btn)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)
	roll_btn = HubUI.button("Roll the pigs", true, 100)
	roll_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_btn.pressed.connect(_on_roll_pressed)
	btn_row.add_child(roll_btn)
	pass_btn = HubUI.button("Bank", false, 100)
	pass_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_btn.pressed.connect(_on_pass_pressed)
	btn_row.add_child(pass_btn)

	_build_rules_overlay()
	_build_game_over_overlay()

	hog_call_modal = HogCallModalScript.new()
	add_child(hog_call_modal)
	# The computer waits while you pick a hog call.
	hog_call_modal.visibility_changed.connect(func(): PigsGame.bot_hold = hog_call_modal.visible)

func _player_panel(p: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = HubUI.PANEL
	st.set_corner_radius_all(18)
	st.set_border_width_all(3)
	st.border_color = HubUI.PANEL
	st.content_margin_left = 18
	st.content_margin_right = 16
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var nm := HubUI.label("", 26, HubUI.INK)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	nm.custom_minimum_size.x = 60
	col.add_child(nm)
	var sub := HubUI.label("", 21, HubUI.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_OFF
	col.add_child(sub)
	var score := RichTextLabel.new()
	score.bbcode_enabled = true
	score.fit_content = true
	score.autowrap_mode = TextServer.AUTOWRAP_OFF
	score.scroll_active = false
	score.custom_minimum_size = Vector2(100, 0)
	score.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score.add_theme_font_size_override("normal_font_size", 40)
	row.add_child(score)
	player_panels[p] = {"style": st, "name": nm, "sub": sub, "score": score}
	return panel

func _build_rules_overlay() -> void:
	rules_overlay = PanelContainer.new()
	rules_overlay.visible = false
	rules_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(HubUI.BG, 0.97)
	style.set_content_margin_all(40)
	rules_overlay.add_theme_stylebox_override("panel", style)
	add_child(rules_overlay)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	rules_overlay.add_child(v)
	var title := HubUI.label("Scoring & odds", 44, HubUI.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var card := HubUI.card()
	v.add_child(card)
	var body := HubUI.label(
		"Side (no dot) 35% · Side (dot) 30%\n"
		+ "   Same side (Sider): 1 · Opposite sides: PIG OUT\n\n"
		+ "Razorback 22%: 5 · double 20\n"
		+ "Trotter 9%: 5 · double 20\n"
		+ "Snouter 3%: 10 · double 40\n"
		+ "Leaning Jowler 0.6%: 15 · double 60\n\n"
		+ "Mixed: add both pigs (Trotter + Snouter = 15)\n"
		+ "Oinker 0.5%: pigs touch, your total goes to 0\n"
		+ "Hog call (20+ points): guess the other player's throw for a 2× swing\n"
		+ "First to bank 100 wins", 23, HubUI.INK)
	card.add_child(body)
	var close_btn := HubUI.button("Close", true, 92)
	close_btn.pressed.connect(func(): rules_overlay.visible = false)
	v.add_child(close_btn)

func _build_game_over_overlay() -> void:
	game_over_overlay = PanelContainer.new()
	game_over_overlay.visible = false
	game_over_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(HubUI.BG, 0.93)
	game_over_overlay.add_theme_stylebox_override("panel", style)
	add_child(game_over_overlay)

	var center := CenterContainer.new()
	game_over_overlay.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(520, 0)
	v.add_theme_constant_override("separation", 22)
	center.add_child(v)
	winner_label = HubUI.label("", 52, HubUI.ACCENT)
	winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(winner_label)
	var rematch_btn := HubUI.button("Play again", true, 100)
	rematch_btn.pressed.connect(func(): PigsGame.request_rematch())
	v.add_child(rematch_btn)
	var end_lobby_btn := HubUI.button("Back to games", false, 92)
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

## "You" for this phone's player, otherwise the player's name.
func _who(p: int) -> String:
	if PigsGame.local_pass_and_play:
		return "Player %d" % (p + 1)
	return "You" if p == PigsGame.get_local_player_index() else PigsGame.player_name(p)

func _update_panels() -> void:
	var g := PigsGame
	for p in player_panels:
		var pp: Dictionary = player_panels[p]
		var mine: bool = not g.local_pass_and_play and p == g.get_local_player_index()
		var nm: String = g.player_name(p)
		if g.vs_bot:
			nm = "You" if p == 0 else "Computer"
		elif mine:
			nm = "%s (you)" % nm
		pp.name.text = nm
		var active: bool = not g.game_over and g.current_turn == p
		var line := "Waiting"
		if g.game_over:
			line = "Winner!" if g.winner_index == p else "Final score"
		elif active:
			if g.local_pass_and_play or mine:
				line = "Rolling" if g.local_pass_and_play else "Your turn"
			else:
				line = "Rolling..."
		elif g.hog_caller == p:
			line = "Hog call!"
		pp.sub.text = line
		pp.sub.add_theme_color_override("font_color", HubUI.ACCENT if active or (g.game_over and g.winner_index == p) else HubUI.MUTED)
		pp.style.border_color = HubUI.ACCENT if active else HubUI.PANEL
		pp.score.text = "[right]%d[color=#9fb0c8][font_size=22] / %d[/font_size][/color][/right]" % [g.scores[p], g.TARGET_SCORE]

func _refresh_ui() -> void:
	_update_panels()
	var g := PigsGame
	var my_turn := g.is_my_turn()
	var roller := _who(g.current_turn)
	if g.game_over:
		turn_banner_label.text = "Game over"
	elif g.local_pass_and_play:
		turn_banner_label.text = "%s's turn" % roller
	elif my_turn:
		turn_banner_label.text = "Your turn"
	else:
		turn_banner_label.text = "%s is rolling..." % roller
	turn_pot_label.text = "Turn pot  %d" % g.turn_points
	pass_btn.text = "Bank %d" % g.turn_points if g.turn_points > 0 else "Bank"

	var did_roll := g.last_event_type in ["SCORE", "PIG_OUT", "OINKER", "WIN"]
	if did_roll:
		pigs_still_rolling = 2
		result_label.text = "Rolling pigs..."
		result_label.add_theme_color_override("font_color", HubUI.INK)
		sfx.play_roll()
		pig1_card.set_pose(g.last_pig_1, g.POS_NAMES[g.last_pig_1], true)
		pig2_card.set_pose(g.last_pig_2, g.POS_NAMES[g.last_pig_2], true)
		hog_call_btn.disabled = true
		roll_btn.disabled = true
		pass_btn.disabled = true
		return

	pig1_card.set_pose(g.last_pig_1, g.POS_NAMES[g.last_pig_1], false)
	pig2_card.set_pose(g.last_pig_2, g.POS_NAMES[g.last_pig_2], false)
	_reveal_outcome()

func _on_single_pig_settled() -> void:
	pigs_still_rolling = maxi(0, pigs_still_rolling - 1)
	if pigs_still_rolling == 0:
		_reveal_outcome()

func _reveal_outcome() -> void:
	var g := PigsGame
	result_label.text = g.last_roll_title

	match g.last_event_type:
		"PIG_OUT", "OINKER":
			result_label.add_theme_color_override("font_color", BAD)
			Input.vibrate_handheld(220)
			sfx.play_pig_out()
		"HOG_CALL":
			result_label.add_theme_color_override("font_color", HubUI.ACCENT)
			Input.vibrate_handheld(75)
			sfx.play_score()
		"SCORE":
			result_label.add_theme_color_override("font_color", GOOD)
			if g.last_roll_delta >= 20:
				Input.vibrate_handheld(90)
				sfx.play_double_score()
			else:
				sfx.play_score()
		"BANK":
			result_label.add_theme_color_override("font_color", GOOD)
			sfx.play_bank()
		"WIN":
			result_label.add_theme_color_override("font_color", GOOD)
			sfx.play_win()
		_:
			result_label.add_theme_color_override("font_color", HubUI.INK)

	var my_turn := g.is_my_turn()
	hog_call_btn.visible = g.can_hog_call()
	hog_call_btn.disabled = false
	roll_btn.disabled = not my_turn
	pass_btn.disabled = (not my_turn) or (g.turn_points <= 0)

	game_over_overlay.visible = g.game_over
	if g.game_over:
		var w := g.winner_index
		var head := "You win!" if (not g.local_pass_and_play and w == g.get_local_player_index()) else "%s wins" % (_who(w) if g.local_pass_and_play else g.player_name(w))
		if g.vs_bot and w == 1:
			head = "The computer wins"
		winner_label.text = "%s\n%d to %d" % [head, g.scores[w], g.scores[1 - w]]
