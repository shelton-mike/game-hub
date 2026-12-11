extends Control
## Rook Over the Top table. Ported from the standalone game; it was laid out
## for a 1080x1920 screen, so it switches the window to that design size while
## it is open and puts the hub's size back when it closes.

const DESIGN_SIZE := Vector2i(1080, 1920)
var _hub_size := Vector2i.ZERO
var sfx: Node = preload("res://games/rook/SoundSynth.gd").new()

@onready var score_label: Label = $TopBar/ScoreLabel
@onready var trump_label: Label = $TopBar/TrumpLabel
@onready var status_label: Label = $CenterArea/StatusLabel
@onready var opp_battery_box: HBoxContainer = $OppZone/OppBattery
@onready var my_battery_box: HBoxContainer = $MyZone/MyBattery
@onready var my_hand_box: Container = $MyZone/HandScroll/MyHand
@onready var trick_box: HBoxContainer = $CenterArea/TrickBox
@onready var action_panel: VBoxContainer = $CenterArea/ActionPanel

var info_label: Label            # "Bid 70 · Trump RED" in the top bar
var player_panels := {}          # player index -> {style, name, sub, score}

var selected_nest_ids: Array[String] = []
var hand_grid: GridContainer = null
var trick_overlay_box: HBoxContainer = null
var pending_bid: int = 50

func _enter_tree() -> void:
	_hub_size = get_tree().root.content_scale_size
	get_tree().root.content_scale_size = DESIGN_SIZE

func _exit_tree() -> void:
	if _hub_size != Vector2i.ZERO:
		get_tree().root.content_scale_size = _hub_size

func _ready() -> void:
	add_child(sfx)
	_build_header()
	var overlay := CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	
	var vp_size := get_viewport_rect().size
	var box_w := vp_size.x - 40.0
	var box_h := 500.0
	var box_pos := Vector2(20.0, (vp_size.y - box_h) * 0.42)
	
	var bg := Panel.new()
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = Color(HubUI.PANEL, 0.96)
	bgs.set_corner_radius_all(30)
	bgs.border_color = HubUI.PANEL.lightened(0.12)
	bgs.set_border_width_all(3)
	bg.add_theme_stylebox_override("panel", bgs)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.position = box_pos
	bg.size = Vector2(box_w, box_h)
	overlay.add_child(bg)
	
	var center := $CenterArea
	center.get_parent().remove_child(center)
	overlay.add_child(center)
	
	center.visible = true
	center.set_anchors_preset(Control.PRESET_TOP_LEFT)
	center.position = box_pos
	center.size = Vector2(box_w, box_h)
	
	trick_overlay_box = HBoxContainer.new()
	trick_overlay_box.alignment = BoxContainer.ALIGNMENT_CENTER
	trick_overlay_box.add_theme_constant_override("separation", 60)
	trick_overlay_box.position = Vector2(20.0, box_pos.y + 110.0)
	trick_overlay_box.size = Vector2(box_w, 340.0)
	trick_overlay_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(trick_overlay_box)
	
	status_label.visible = true
	status_label.custom_minimum_size = Vector2(box_w - 30.0, 85)
	status_label.add_theme_font_size_override("font_size", 42)
	status_label.mouse_filter = Control.MOUSE_FILTER_STOP
	status_label.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and not RookNet.is_host:
			RookNet.request_sync()
	)
	action_panel.visible = true
	
	var hand_scroll := $MyZone/HandScroll
	hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hand_scroll.custom_minimum_size = Vector2(1040, 470)
	
	$MyZone.offset_top = -780.0
	$MyZone.offset_bottom = -20.0
	
	hand_grid = GridContainer.new()
	hand_grid.columns = 5
	hand_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_grid.add_theme_constant_override("h_separation", 12)
	hand_grid.add_theme_constant_override("v_separation", 12)
	my_hand_box.replace_by(hand_grid)
	my_hand_box.queue_free()
	
	RookGame.state_updated.connect(_refresh_ui)
	RookGame.play_sfx.connect(_on_play_sfx)
	call_deferred("_refresh_ui")

## Hub-style top area, sized for the 1080-wide design screen: a row with Leave
## and the bid / trump, then one panel per player (name, score, whose turn).
func _build_header() -> void:
	var bg := ColorRect.new()
	bg.color = HubUI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)

	var top: HBoxContainer = $TopBar
	score_label.visible = false
	trump_label.visible = false
	top.add_theme_constant_override("separation", 18)
	var leave := HubUI.button("‹ Leave", false, 90)
	leave.custom_minimum_size.x = 220
	leave.add_theme_font_size_override("font_size", 40)
	leave.pressed.connect(_on_leave_pressed)
	top.add_child(leave)
	var info := PanelContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ist := HubUI._box(HubUI.PANEL, 22)
	info.add_theme_stylebox_override("panel", ist)
	top.add_child(info)
	info_label = HubUI.label("", 38, HubUI.INK)
	info_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.add_child(info_label)

	var players := HBoxContainer.new()
	players.add_theme_constant_override("separation", 18)
	players.set_anchors_preset(Control.PRESET_TOP_WIDE)
	players.offset_left = 20
	players.offset_right = -20
	players.offset_top = 128
	players.offset_bottom = 250
	add_child(players)
	var me := _my_peer()
	for p in [me, 1 - me]:
		players.add_child(_player_panel(p))
	# Opponent's battery goes under the panels.
	$OppZone.offset_top = 272
	$OppZone.offset_bottom = 520

func _player_panel(p: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = HubUI.PANEL
	st.set_corner_radius_all(24)
	st.set_border_width_all(5)
	st.border_color = HubUI.PANEL
	st.content_margin_left = 26
	st.content_margin_right = 26
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var nm := HubUI.label("", 38, HubUI.INK)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	nm.custom_minimum_size.x = 80
	col.add_child(nm)
	var sub := HubUI.label("", 30, HubUI.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_OFF
	col.add_child(sub)
	var score := HubUI.label("", 56, HubUI.INK)
	score.autowrap_mode = TextServer.AUTOWRAP_OFF
	score.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(score)
	player_panels[p] = {"style": st, "name": nm, "sub": sub, "score": score}
	return panel

## Whose move it is right now (-1 if nobody's).
func _active_peer() -> int:
	match RookGame.current_phase:
		RookGame.Phase.BIDDING, RookGame.Phase.PLAYING:
			return RookGame.turn_peer
		RookGame.Phase.NEST_EXCHANGE, RookGame.Phase.TRUMP_SELECT:
			return RookGame.high_bidder
	return -1

func _update_header() -> void:
	var me := _my_peer()
	var bid: int = RookGame.high_bid
	var trump: String = RookGame.trump_suit
	var parts: Array = []
	parts.append("Bid %d" % bid if RookGame.high_bidder >= 0 else "No bid yet")
	parts.append("Trump %s" % trump.capitalize() if trump != "" else "Trump not set")
	parts.append("To 200")
	info_label.text = "   ·   ".join(parts)
	info_label.add_theme_color_override("font_color", _suit_color(trump).lightened(0.35) if trump != "" else HubUI.INK)
	var active := _active_peer()
	for p in player_panels:
		var pp: Dictionary = player_panels[p]
		var mine: bool = p == me
		if RookGame.vs_bot:
			pp.name.text = "You" if mine else "Computer"
		else:
			pp.name.text = "%s (you)" % RookNet.player_name(p) if mine else RookNet.player_name(p)
		pp.score.text = str(RookGame.scores[p])
		var line := ""
		if p == active:
			match RookGame.current_phase:
				RookGame.Phase.BIDDING: line = "Your bid" if mine else "Bidding..."
				RookGame.Phase.NEST_EXCHANGE: line = "Your nest" if mine else "Using the nest..."
				RookGame.Phase.TRUMP_SELECT: line = "Pick trump" if mine else "Picking trump..."
				_: line = "Your turn" if mine else ("Thinking..." if RookGame.vs_bot else "Their turn")
		elif RookGame.high_bidder == p and RookGame.current_phase != RookGame.Phase.BIDDING:
			line = "Bid %d" % bid
		elif RookGame.current_phase == RookGame.Phase.PLAYING or RookGame.current_phase == RookGame.Phase.ROUND_OVER:
			line = "%d this round" % RookGame.round_points[p]
		else:
			line = "Waiting"
		pp.sub.text = line
		pp.sub.add_theme_color_override("font_color", HubUI.ACCENT if p == active else HubUI.MUTED)
		pp.style.border_color = HubUI.ACCENT if p == active else HubUI.PANEL

func _on_leave_pressed() -> void:
	RookNet.cancel_or_leave()
	get_tree().change_scene_to_file("res://hub/Room.tscn")

func _my_peer() -> int:
	return 0 if RookNet.is_host else 1

func _refresh_ui() -> void:
	var me: int = _my_peer()
	var opp: int = 1 - me
	
	_update_header()
	
	if RookGame.batteries.size() == 2 and RookGame.batteries[me].size() == 5:
		_render_battery(opp_battery_box, RookGame.batteries[opp], false)
		_render_battery(my_battery_box, RookGame.batteries[me], true)
	if RookGame.hands.size() == 2:
		_render_hand(RookGame.hands[me])
	
	_render_trick()
	_render_phase_controls(me)
	
func _render_battery(container: HBoxContainer, battery_slots: Array, interactive: bool) -> void:
	for child in container.get_children():
		child.queue_free()
	
	if battery_slots.size() < 5:
		return
	
	for i in range(5):
		var slot: Dictionary = battery_slots[i]
		if slot["up"] != null:
			var c: Dictionary = slot["up"]
			var playable: bool = interactive and RookGame.can_play_card(_my_peer(), c)
			var card_btn := _build_rook_card(c, Vector2(188, 235), playable, slot["down"] != null, false)
			if interactive:
				card_btn.pressed.connect(_on_battery_card_pressed.bind(i))
			container.add_child(card_btn)
		else:
			var empty_btn := Button.new()
			empty_btn.custom_minimum_size = Vector2(188, 235)
			empty_btn.text = "EMPTY"
			empty_btn.add_theme_font_size_override("font_size", 26)
			empty_btn.disabled = true
			_style_button(empty_btn, HubUI.PANEL.lightened(0.15), HubUI.INK)
			container.add_child(empty_btn)

func _render_hand(hand_cards: Array) -> void:
	for child in hand_grid.get_children():
		child.queue_free()
	
	hand_grid.columns = 7 if hand_cards.size() > 10 else 5
	var card_w: float = 138.0 if hand_cards.size() > 10 else 194.0
	var card_h: float = 222.0
	
	var me: int = _my_peer()
	var is_nest_phase: bool = (RookGame.current_phase == RookGame.Phase.NEST_EXCHANGE and RookGame.high_bidder == me)
	
	for i in range(hand_cards.size()):
		var c: Dictionary = hand_cards[i]
		var is_selected: bool = is_nest_phase and (c["id"] in selected_nest_ids)
		var playable: bool = is_nest_phase or RookGame.can_play_card(me, c)
		var card_btn := _build_rook_card(c, Vector2(card_w, card_h), playable, false, is_selected)
		
		if is_nest_phase:
			card_btn.pressed.connect(_toggle_nest_card.bind(c["id"]))
		else:
			card_btn.pressed.connect(_on_hand_card_pressed.bind(i))
		hand_grid.add_child(card_btn)

func _render_trick() -> void:
	for child in trick_box.get_children():
		child.queue_free()
	
	trick_box.visible = not RookGame.current_trick.is_empty()
	trick_box.custom_minimum_size = Vector2(960, 320)
	trick_box.alignment = BoxContainer.ALIGNMENT_CENTER
	trick_box.add_theme_constant_override("separation", 60)
	
	for play in RookGame.current_trick:
		var slot_box := VBoxContainer.new()
		slot_box.alignment = BoxContainer.ALIGNMENT_CENTER
		slot_box.add_theme_constant_override("separation", 8)
		
		var who_lbl := Label.new()
		var play_peer: int = int(play["peer"])
		who_lbl.text = "You" if play_peer == _my_peer() else RookNet.player_name(play_peer)
		who_lbl.add_theme_color_override("font_color", HubUI.MUTED)
		who_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		who_lbl.add_theme_font_size_override("font_size", 30)
		slot_box.add_child(who_lbl)
		
		var card_vis := _build_rook_card(play["card"], Vector2(210, 265), true, false, false)
		card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_box.add_child(card_vis)
		trick_box.add_child(slot_box)

func _build_rook_card(c: Dictionary, card_size: Vector2, enabled: bool, has_hidden_under: bool, is_discard: bool) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = card_size
	btn.disabled = not enabled
	btn.clip_contents = true
	
	var suit: String = c["suit"]
	var rank: int = int(c["rank"])
	var pts: int = RookGame.get_card_points(c)
	var base_col: Color = _suit_color(suit)
	
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.97, 0.97, 0.95) if enabled else Color(0.68, 0.69, 0.72)
	style.border_color = Color(1.0, 0.85, 0.1) if is_discard else base_col
	style.set_border_width_all(8 if is_discard else 6)
	style.set_corner_radius_all(16)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("disabled", style)
	
	var header := ColorRect.new()
	header.color = base_col
	# Anchored to the full width: the button can end up wider than card_size
	# (e.g. in the trick area), and a fixed size left the band short.
	header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header.offset_bottom = 44
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(header)
	
	var suit_lbl := Label.new()
	suit_lbl.text = suit
	suit_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	suit_lbl.offset_bottom = 44
	suit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	suit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	suit_lbl.add_theme_font_size_override("font_size", 22 if card_size.x < 160 else 25)
	suit_lbl.add_theme_color_override("font_color", Color.WHITE)
	suit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(suit_lbl)
	
	var rank_lbl := Label.new()
	rank_lbl.text = str(rank)
	rank_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	rank_lbl.offset_top = 44
	rank_lbl.offset_bottom = -46
	rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank_lbl.add_theme_font_size_override("font_size", 64 if card_size.x < 160 else 78)
	rank_lbl.add_theme_color_override("font_color", base_col.darkened(0.15))
	rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(rank_lbl)
	
	var footer_lbl := Label.new()
	footer_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer_lbl.offset_left = 6
	footer_lbl.offset_right = -6
	footer_lbl.offset_top = -46
	footer_lbl.offset_bottom = -8
	footer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer_lbl.add_theme_font_size_override("font_size", 22)
	footer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	if is_discard:
		footer_lbl.text = "DISCARD"
		footer_lbl.add_theme_color_override("font_color", Color(0.85, 0.25, 0.0))
	elif pts > 0:
		footer_lbl.text = "+%d PTS" % pts
		footer_lbl.add_theme_color_override("font_color", Color(0.72, 0.48, 0.0))
	elif has_hidden_under:
		footer_lbl.text = "+1 HIDDEN"
		footer_lbl.add_theme_color_override("font_color", Color(0.25, 0.30, 0.38))
	btn.add_child(footer_lbl)
	
	return btn

func _render_phase_controls(me: int) -> void:
	for child in action_panel.get_children():
		child.queue_free()
	
	var is_my_turn: bool = (RookGame.turn_peer == me)
	var them: String = RookNet.player_name(1 - me)
	status_label.add_theme_color_override("font_color", HubUI.ACCENT if _active_peer() == me else HubUI.INK)
	match RookGame.current_phase:
		RookGame.Phase.BIDDING:
			status_label.text = "Your bid (50-100)" if is_my_turn else "Waiting for %s's bid..." % them
			if is_my_turn:
				var min_valid: int = max(50, RookGame.high_bid + 5)
				if min_valid <= 100:
					pending_bid = clampi(pending_bid, min_valid, 100)
					
					var step_row := HBoxContainer.new()
					step_row.alignment = BoxContainer.ALIGNMENT_CENTER
					step_row.add_theme_constant_override("separation", 18)
					
					var minus_btn := _make_step_button("-5", pending_bid > min_valid)
					minus_btn.pressed.connect(_on_adjust_bid.bind(-5))
					step_row.add_child(minus_btn)
					
					var plus5_btn := _make_step_button("+5", pending_bid + 5 <= 100)
					plus5_btn.pressed.connect(_on_adjust_bid.bind(5))
					step_row.add_child(plus5_btn)
					
					var plus10_btn := _make_step_button("+10", pending_bid + 10 <= 100)
					plus10_btn.pressed.connect(_on_adjust_bid.bind(10))
					step_row.add_child(plus10_btn)
					
					action_panel.add_child(step_row)
					
					var bid_btn := _make_action_button("Bid %d" % pending_bid, true)
					bid_btn.pressed.connect(_on_bid_pressed.bind(pending_bid))
					action_panel.add_child(bid_btn)
				
					var pass_btn := _make_action_button("Pass")
					pass_btn.pressed.connect(_on_bid_pressed.bind(0))
					action_panel.add_child(pass_btn)

		
		RookGame.Phase.NEST_EXCHANGE:
			if RookGame.high_bidder == me:
				status_label.text = "Tap 4 cards to put in the nest (%d/4)" % selected_nest_ids.size()
				var confirm_btn := _make_action_button("Put these 4 in the nest", true)
				confirm_btn.disabled = (selected_nest_ids.size() != 4)
				confirm_btn.pressed.connect(_on_confirm_nest_pressed)
				action_panel.add_child(confirm_btn)
			else:
				status_label.text = "%s is swapping cards with the nest..." % them
		
		RookGame.Phase.TRUMP_SELECT:
			if RookGame.high_bidder == me:
				status_label.text = "Choose the trump colour:"
				for s in RookGame.SUITS:
					var s_btn := _make_action_button(s.capitalize())
					_style_button(s_btn, _suit_color(s), Color.WHITE)
					s_btn.pressed.connect(_on_trump_pressed.bind(s))
					action_panel.add_child(s_btn)
			else:
				status_label.text = "%s is choosing trump..." % them
		
		RookGame.Phase.PLAYING:
			status_label.text = "Your turn: tap a card in your hand or battery" if is_my_turn else "%s's turn..." % them
		
		RookGame.Phase.ROUND_OVER:
			var s: Dictionary = RookGame.last_round_summary
			if not s.is_empty():
				var bidder_is_me: bool = (int(s["bidder"]) == me)
				var bidder_name: String = "You" if bidder_is_me else them
				var bid_val: int = int(s["bid"])
				var my_pts: int = int(s["round_pts"][me])
				var opp_pts: int = int(s["round_pts"][1 - me])
				var made: bool = bool(s["made"])
				
				var other_name: String = them if bidder_is_me else "you"
				var outcome_line := "%s made the %d bid!" % [bidder_name, bid_val] if made else "%s went set! Double points for %s." % [bidder_name, other_name]
				status_label.text = "%s\nThis round: you %d, %s %d" % [outcome_line, my_pts, them, opp_pts]
			else:
				status_label.text = "Round Complete!"
			
			if RookGame.is_host:
				var next_btn := _make_action_button("Deal next round", true)
				next_btn.pressed.connect(_on_next_round_pressed)
				action_panel.add_child(next_btn)
			else:
				var wait := HubUI.label("Waiting for %s to deal..." % them, 32, HubUI.MUTED)
				wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				action_panel.add_child(wait)
		
		RookGame.Phase.GAME_OVER:
			var won: bool = RookGame.scores[me] >= RookGame.scores[1 - me]
			status_label.text = "You win the match!" if won else "%s wins the match" % them
			var rematch_btn := _make_action_button("Play again", true)
			rematch_btn.pressed.connect(_on_rematch_pressed)
			action_panel.add_child(rematch_btn)
		
		_:
			status_label.text = "Waiting for %s to deal..." % RookNet.player_name(0)

func _on_bid_pressed(amount: int) -> void:
	RookGame.submit_bid(_my_peer(), amount)

func _on_confirm_nest_pressed() -> void:
	RookGame.discard_to_nest(_my_peer(), selected_nest_ids.duplicate())
	selected_nest_ids.clear()

func _on_trump_pressed(suit: String) -> void:
	RookGame.select_trump(_my_peer(), suit)

func _on_battery_card_pressed(slot_index: int) -> void:
	RookGame.play_card(_my_peer(), "battery", slot_index)

func _on_hand_card_pressed(card_index: int) -> void:
	RookGame.play_card(_my_peer(), "hand", card_index)

func _on_next_round_pressed() -> void:
	RookGame.start_new_round()

func _on_rematch_pressed() -> void:
	RookNet.request_rematch()

func _on_adjust_bid(delta: int) -> void:
	var min_valid: int = max(50, RookGame.high_bid + 5)
	pending_bid = clampi(pending_bid + delta, min_valid, 100)
	sfx.play("card_tap")
	Input.vibrate_handheld(20)
	_refresh_ui()

func _make_step_button(label_text: String, is_enabled: bool) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(165, 86)
	btn.disabled = not is_enabled
	btn.add_theme_font_size_override("font_size", 36)
	btn.text = label_text
	_style_button(btn, HubUI.BG.lightened(0.06), HubUI.INK)
	return btn

func _make_action_button(label_text: String, primary: bool = false) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(560, 96)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 38)
	btn.text = label_text
	if primary:
		_style_button(btn, HubUI.ACCENT, Color("#1a1306"))
	else:
		_style_button(btn, HubUI.BG.lightened(0.06), HubUI.INK)
	return btn

## Hub look for a button: rounded, flat colour, darker when pressed or disabled.
func _style_button(btn: Button, base: Color, ink: Color) -> void:
	btn.add_theme_stylebox_override("normal", HubUI._box(base, 22))
	btn.add_theme_stylebox_override("hover", HubUI._box(base.lightened(0.08), 22))
	btn.add_theme_stylebox_override("pressed", HubUI._box(base.darkened(0.15), 22))
	btn.add_theme_stylebox_override("disabled", HubUI._box(base.darkened(0.35), 22))
	btn.add_theme_stylebox_override("focus", HubUI._box(Color(0, 0, 0, 0), 22))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(k, ink)
	btn.add_theme_color_override("font_disabled_color", ink.darkened(0.45) if ink != HubUI.INK else HubUI.MUTED)

func _toggle_nest_card(card_id: String) -> void:
	if card_id in selected_nest_ids:
		selected_nest_ids.erase(card_id)
	elif selected_nest_ids.size() < 4:
		selected_nest_ids.append(card_id)
	Input.vibrate_handheld(25)
	_refresh_ui()

func _suit_color(suit: String) -> Color:
	match suit:
		"RED": return Color(0.84, 0.16, 0.18)
		"YELLOW": return Color(0.85, 0.62, 0.04)
		"GREEN": return Color(0.11, 0.62, 0.26)
		"BLACK": return Color(0.16, 0.18, 0.24)
	return Color.WHITE

func _on_play_sfx(sfx_name: String) -> void:
	sfx.play(sfx_name)
	match sfx_name:
		"card_tap":
			Input.vibrate_handheld(25)
		"card_play":
			Input.vibrate_handheld(45)
		"trump_set":
			Input.vibrate_handheld(70)
		"trick_win":
			Input.vibrate_handheld(95)
		"win_fanfare":
			Input.vibrate_handheld(250)
		_:
			Input.vibrate_handheld(35)
