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
	_add_leave_button()
	var overlay := CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	
	var vp_size := get_viewport_rect().size
	var box_w := vp_size.x - 40.0
	var box_h := 500.0
	var box_pos := Vector2(20.0, (vp_size.y - box_h) * 0.42)
	
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.09, 0.13, 0.90)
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

func _add_leave_button() -> void:
	var leave := Button.new()
	leave.text = "‹ Leave"
	leave.custom_minimum_size = Vector2(170, 80)
	leave.add_theme_font_size_override("font_size", 30)
	leave.pressed.connect(_on_leave_pressed)
	$TopBar.add_child(leave)
	$TopBar.move_child(leave, 0)

func _on_leave_pressed() -> void:
	RookNet.cancel_or_leave()
	get_tree().change_scene_to_file("res://hub/Room.tscn")

func _my_peer() -> int:
	return 0 if RookNet.is_host else 1

func _refresh_ui() -> void:
	var me: int = _my_peer()
	var opp: int = 1 - me
	
	score_label.text = "You: %d  |  Opp: %d  (Goal: 200)" % [RookGame.scores[me], RookGame.scores[opp]]
	trump_label.text = "Trump: %s  |  Bid: %d" % [
		RookGame.trump_suit if RookGame.trump_suit != "" else "TBD",
		max(50, RookGame.high_bid)
	]
	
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
		who_lbl.text = "YOU PLAYED" if play_peer == _my_peer() else "OPP PLAYED"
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
	header.size = Vector2(card_size.x, 44)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(header)
	
	var suit_lbl := Label.new()
	suit_lbl.text = suit
	suit_lbl.size = Vector2(card_size.x, 44)
	suit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	suit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	suit_lbl.add_theme_font_size_override("font_size", 22 if card_size.x < 160 else 25)
	suit_lbl.add_theme_color_override("font_color", Color.WHITE)
	suit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(suit_lbl)
	
	var rank_lbl := Label.new()
	rank_lbl.text = str(rank)
	rank_lbl.position = Vector2(0, 44)
	rank_lbl.size = Vector2(card_size.x, card_size.y - 90)
	rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank_lbl.add_theme_font_size_override("font_size", 64 if card_size.x < 160 else 78)
	rank_lbl.add_theme_color_override("font_color", base_col.darkened(0.15))
	rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(rank_lbl)
	
	var footer_lbl := Label.new()
	footer_lbl.position = Vector2(6, card_size.y - 46)
	footer_lbl.size = Vector2(card_size.x - 12, 38)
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
	match RookGame.current_phase:
		RookGame.Phase.BIDDING:
			status_label.text = "Your Bid (50-100)" if is_my_turn else "Waiting for opponent's bid..."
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
					
					var bid_btn := _make_action_button("Place Bid: %d" % pending_bid)
					bid_btn.pressed.connect(_on_bid_pressed.bind(pending_bid))
					action_panel.add_child(bid_btn)
				
					var pass_btn := _make_action_button("Pass")
					pass_btn.pressed.connect(_on_bid_pressed.bind(0))
					action_panel.add_child(pass_btn)

		
		RookGame.Phase.NEST_EXCHANGE:
			if RookGame.high_bidder == me:
				status_label.text = "Tap 4 cards to put in Nest (%d/4)" % selected_nest_ids.size()
				var confirm_btn := _make_action_button("Confirm 4 Nest Discards")
				confirm_btn.disabled = (selected_nest_ids.size() != 4)
				confirm_btn.pressed.connect(_on_confirm_nest_pressed)
				action_panel.add_child(confirm_btn)
			else:
				status_label.text = "Opponent is exchanging with the Nest..."
		
		RookGame.Phase.TRUMP_SELECT:
			if RookGame.high_bidder == me:
				status_label.text = "Choose Trump Color:"
				for s in RookGame.SUITS:
					var s_btn := _make_action_button(s)
					s_btn.modulate = _suit_color(s).lightened(0.25)
					s_btn.pressed.connect(_on_trump_pressed.bind(s))
					action_panel.add_child(s_btn)
			else:
				status_label.text = "Opponent is choosing Trump..."
		
		RookGame.Phase.PLAYING:
			status_label.text = "Your Turn (Tap Hand or Battery)" if is_my_turn else "Opponent's Turn..."
		
		RookGame.Phase.ROUND_OVER:
			var s: Dictionary = RookGame.last_round_summary
			if not s.is_empty():
				var bidder_is_me: bool = (int(s["bidder"]) == me)
				var bidder_name: String = "You" if bidder_is_me else "Opponent"
				var bid_val: int = int(s["bid"])
				var my_pts: int = int(s["round_pts"][me])
				var opp_pts: int = int(s["round_pts"][1 - me])
				var made: bool = bool(s["made"])
				
				var outcome_line := "%s MADE the %d bid!" % [bidder_name, bid_val] if made else "%s SET! Opponent scores 2x!" % bidder_name
				status_label.text = "%s\nRound Pts — You: %d | Opp: %d" % [outcome_line, my_pts, opp_pts]
			else:
				status_label.text = "Round Complete!"
			
			if RookGame.is_host:
				var next_btn := _make_action_button("Deal Next Round")
				next_btn.pressed.connect(_on_next_round_pressed)
				action_panel.add_child(next_btn)
		
		RookGame.Phase.GAME_OVER:
			var won: bool = RookGame.scores[me] >= RookGame.scores[1 - me]
			status_label.text = "YOU WIN THE MATCH!" if won else "OPPONENT WINS!"
			var rematch_btn := _make_action_button("Play Again (Rematch)")
			rematch_btn.pressed.connect(_on_rematch_pressed)
			action_panel.add_child(rematch_btn)
		
		_:
			status_label.text = "Waiting for Host deal..."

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
	return btn

func _make_action_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(560, 96)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 38)
	btn.text = label_text
	return btn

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
