extends Control
## The cribbage table, built in code for the hub's 720x1280 portrait screen.
## It only draws CribGame's state and turns taps into moves through CribNet.

const FELT := Color("#1b4d36")
const FELT_DARK := Color("#143b29")
const HAND_CARD := Vector2(104, 146)
const PILE_CARD := Vector2(84, 118)
const OPP_CARD := Vector2(58, 82)
const SHOW_CARD := Vector2(66, 92)

var board: CribBoard
var status_lbl: Label
var opp_row: HBoxContainer
var starter_box: Control
var starter_cap: Label
var crib_box: Control
var crib_cap: Label
var count_lbl: Label
var pile_row: HBoxContainer
var log_main: Label
var log_prev: Label
var hint_lbl: Label
var hand_area: Control
var action_btn: Button
var overlay: PanelContainer

var selected: Array = []
var conn_text := ""
var _pending := false

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = FELT
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	col.add_child(top)
	var leave := HubUI.button("‹ Leave", false, 64)
	leave.custom_minimum_size.x = 150
	leave.pressed.connect(_leave)
	top.add_child(leave)
	status_lbl = HubUI.label("", 24, HubUI.MUTED)
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(status_lbl)

	board = CribBoard.new()
	board.custom_minimum_size = Vector2(0, 176)
	col.add_child(board)

	opp_row = HBoxContainer.new()
	opp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	opp_row.add_theme_constant_override("separation", -22)
	opp_row.custom_minimum_size = Vector2(0, OPP_CARD.y)
	col.add_child(opp_row)

	# Middle: starter and crib on the left, the count and played cards on the right.
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 18)
	col.add_child(mid)
	var left := HBoxContainer.new()
	left.add_theme_constant_override("separation", 14)
	mid.add_child(left)
	var sv := VBoxContainer.new()
	left.add_child(sv)
	starter_box = Control.new()
	starter_box.custom_minimum_size = PILE_CARD
	sv.add_child(starter_box)
	starter_cap = _caption()
	sv.add_child(starter_cap)
	var cv := VBoxContainer.new()
	left.add_child(cv)
	crib_box = Control.new()
	crib_box.custom_minimum_size = PILE_CARD
	cv.add_child(crib_box)
	crib_cap = _caption()
	cv.add_child(crib_cap)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	mid.add_child(right)
	count_lbl = HubUI.label("", 34, HubUI.INK)
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(count_lbl)
	pile_row = HBoxContainer.new()
	pile_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pile_row.add_theme_constant_override("separation", -52)
	pile_row.custom_minimum_size = Vector2(0, PILE_CARD.y)
	right.add_child(pile_row)

	log_main = HubUI.label("", 30, HubUI.ACCENT)
	log_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(log_main)
	log_prev = HubUI.label("", 23, HubUI.MUTED)
	log_prev.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(log_prev)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	hint_lbl = HubUI.label("", 27, HubUI.INK)
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint_lbl)
	hand_area = Control.new()
	hand_area.custom_minimum_size = Vector2(0, HAND_CARD.y + 26)
	col.add_child(hand_area)
	action_btn = HubUI.button("", true, 92)
	action_btn.pressed.connect(_on_action)
	col.add_child(action_btn)

	overlay = PanelContainer.new()
	var os := StyleBoxFlat.new()
	os.bg_color = FELT_DARK
	os.set_corner_radius_all(22)
	os.border_color = Color("#2f6e4f")
	os.set_border_width_all(3)
	os.content_margin_left = 24
	os.content_margin_right = 24
	os.content_margin_top = 20
	os.content_margin_bottom = 20
	overlay.add_theme_stylebox_override("panel", os)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.offset_left = 14
	overlay.offset_right = -14
	overlay.offset_bottom = -18
	overlay.visible = false
	add_child(overlay)

	CribGame.state_changed.connect(_refresh)
	CribNet.connection_status_changed.connect(_on_conn)
	hand_area.resized.connect(_layout_hand)
	_refresh()
	if not CribGame.is_host and CribNet.is_connected:
		CribNet.request_sync()

func _exit_tree() -> void:
	if CribGame.state_changed.is_connected(_refresh):
		CribGame.state_changed.disconnect(_refresh)
	if CribNet.connection_status_changed.is_connected(_on_conn):
		CribNet.connection_status_changed.disconnect(_on_conn)

func _caption() -> Label:
	var l := HubUI.label("", 20, HubUI.MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

# ------------------------------------------------------------------ helpers

func _me() -> int:
	return CribGame.me

func _opp() -> int:
	return 1 - CribGame.me

func _who(p: int) -> String:
	if p < 0:
		return ""
	return "You" if p == _me() else str(CribGame.names[p])

func _whose(p: int) -> String:
	return "Your" if p == _me() else "%s's" % CribGame.names[p]

func _clear(n: Node) -> void:
	for c in n.get_children():
		c.queue_free()

func _log_text(e: Dictionary) -> String:
	var who := _who(int(e.p))
	return str(e.t) if who == "" else "%s: %s" % [who, e.t]

# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	_pending = false
	var g := CribGame
	var me := _me()
	var opp := _opp()
	var P := CribGame.Phase

	board.set_state([g.names[opp], "You"], [g.scores[opp], g.scores[me]],
		[g.back_pegs[opp], g.back_pegs[me]], -1 if g.phase == P.WAITING else (1 if g.dealer == me else 0))

	if conn_text != "" and not g.vs_bot and not CribNet.is_connected:
		status_lbl.text = conn_text
		status_lbl.add_theme_color_override("font_color", HubUI.DANGER)
	else:
		status_lbl.add_theme_color_override("font_color", HubUI.MUTED)
		status_lbl.text = "Dealing..." if g.phase == P.WAITING else "Hand %d · %s crib" % [g.hand_no, _whose(g.dealer)]

	# Opponent's hand (face down until the show).
	_clear(opp_row)
	for c in g.hands[opp]:
		opp_row.add_child(CribCard.make(c, OPP_CARD))

	# Starter / deck and crib.
	_clear(starter_box)
	if g.phase != P.WAITING:
		starter_box.add_child(CribCard.make(g.starter, PILE_CARD))
	starter_cap.text = "Starter" if g.starter >= 0 else "Deck"
	_clear(crib_box)
	if not g.crib.is_empty():
		crib_box.add_child(CribCard.make(-1, PILE_CARD))
	crib_cap.text = "%s crib" % _whose(g.dealer) if g.phase != P.WAITING else ""

	# The count and the cards played since it was last reset.
	_clear(pile_row)
	for c in g.pile:
		pile_row.add_child(CribCard.make(c, PILE_CARD))
	count_lbl.text = "Count  %d" % g.count if g.phase == P.PEGGING else ""

	var lines := g.log_lines
	log_main.text = _log_text(lines[-1]) if lines.size() > 0 else ""
	log_prev.text = _log_text(lines[-2]) if lines.size() > 1 else ""

	# My hand.
	for c in selected.duplicate():
		if not g.hands[me].has(c):
			selected.erase(c)
	_build_hand()

	# Hint and the action button.
	action_btn.visible = false
	match g.phase:
		P.WAITING:
			hint_lbl.text = "Waiting for the deal..."
		P.DISCARD:
			if g.discarded[me]:
				hint_lbl.text = "Waiting for %s to discard..." % g.names[opp]
			else:
				hint_lbl.text = "Pick 2 cards for %s crib" % _whose(g.dealer).to_lower()
				action_btn.visible = true
				action_btn.text = "Send to crib" if selected.size() == 2 else "Pick %d more" % (2 - selected.size())
				action_btn.disabled = selected.size() != 2
		P.PEGGING:
			if g.turn == me:
				hint_lbl.text = "Your turn: tap a card to play"
			else:
				hint_lbl.text = "%s's turn" % g.names[opp]
		_:
			hint_lbl.text = ""
	_build_overlay()

func _build_hand() -> void:
	_clear(hand_area)
	_layout_hand()

func _layout_hand() -> void:
	var g := CribGame
	var me := _me()
	var cards: Array = g.hands[me].duplicate()
	if g.phase == CribGame.Phase.SHOW or g.phase == CribGame.Phase.GAME_OVER:
		cards = []
	cards.sort_custom(func(a, b): return CribScore.rank(a) * 4 + CribScore.suit(a) < CribScore.rank(b) * 4 + CribScore.suit(b))
	for c in hand_area.get_children():
		c.queue_free()
	var n := cards.size()
	if n == 0:
		return
	var gap := 8.0
	var w := hand_area.size.x if hand_area.size.x > 0 else 680.0
	var total := n * HAND_CARD.x + (n - 1) * gap
	if total > w:
		gap = (w - n * HAND_CARD.x) / max(1, n - 1)
		total = w
	var x := (w - total) / 2.0
	var my_turn := g.phase == CribGame.Phase.PEGGING and g.turn == me
	for c in cards:
		var k := CribCard.make(c, HAND_CARD)
		k.selected = selected.has(c)
		k.position = Vector2(x, 0 if k.selected else 26)
		if my_turn and g.count + CribScore.value(c) > 31:
			k.dim = true
		k.pressed.connect(_on_card)
		hand_area.add_child(k)
		x += HAND_CARD.x + gap

func _build_overlay() -> void:
	var g := CribGame
	var P := CribGame.Phase
	var open := g.phase == P.SHOW or g.phase == P.GAME_OVER
	overlay.visible = open
	_clear(overlay)
	if not open:
		return
	overlay.offset_top = board.get_global_rect().end.y - get_global_rect().position.y + 12 if board.size.y > 0 else 300

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	overlay.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)

	var title := ""
	if g.phase == P.GAME_OVER:
		title = "You win!" if g.winner == _me() else "%s wins" % g.names[g.winner]
	else:
		title = "The show"
	var t := HubUI.label(title, 44, HubUI.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	if g.phase == P.GAME_OVER:
		var sc := HubUI.status("%d to %d" % [g.scores[g.winner], g.scores[1 - g.winner]])
		box.add_child(sc)

	if not g.show.is_empty():
		var pone := 1 - g.dealer
		_show_section(box, "%s hand" % _whose(pone), g.kept[pone], g.show.get("pone", {}))
		_show_section(box, "%s hand" % _whose(g.dealer), g.kept[g.dealer], g.show.get("dealer", {}))
		_show_section(box, "%s crib" % _whose(g.dealer), g.crib, g.show.get("crib", {}))

	var btns := VBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	box.add_child(btns)
	if g.phase == P.SHOW:
		var b := HubUI.button("Next hand", true, 92)
		if g.ready_flags[_me()]:
			b.text = "Waiting for %s..." % g.names[_opp()]
			b.disabled = true
		b.pressed.connect(func(): _send({"type": "READY"}))
		btns.add_child(b)
	else:
		var again := HubUI.button("Play again", true, 92)
		again.pressed.connect(func(): _send({"type": "REMATCH"}))
		btns.add_child(again)
		var out := HubUI.button("Back to games", false, 84)
		out.pressed.connect(_leave)
		btns.add_child(out)

func _show_section(box: VBoxContainer, heading: String, cards: Array, res: Dictionary) -> void:
	var g := CribGame
	var total := int(res.get("total", 0))
	var head := HubUI.label("%s  ·  %d" % [heading, total], 28, HubUI.INK)
	box.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for c in cards:
		row.add_child(CribCard.make(c, SHOW_CARD))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	row.add_child(gap)
	var st := CribCard.make(g.starter, SHOW_CARD)
	st.glow = true
	row.add_child(st)
	box.add_child(row)
	var parts: Array = []
	for it in res.get("items", []):
		parts.append("%s: %d" % [it[0], it[1]])
	var detail := HubUI.label(" · ".join(parts) if parts.size() > 0 else "No points", 22, HubUI.MUTED)
	box.add_child(detail)

# ------------------------------------------------------------------ input

func _on_card(c: int) -> void:
	var g := CribGame
	if _pending:
		return
	match g.phase:
		CribGame.Phase.DISCARD:
			if g.discarded[_me()]:
				return
			if selected.has(c):
				selected.erase(c)
			elif selected.size() < 2:
				selected.append(c)
			else:
				selected[1] = c
			_refresh()
		CribGame.Phase.PEGGING:
			if g.turn == _me() and g.count + CribScore.value(c) <= 31:
				_send({"type": "PLAY", "card": c})

func _on_action() -> void:
	if CribGame.phase == CribGame.Phase.DISCARD and selected.size() == 2:
		var cards := selected.duplicate()
		selected.clear()
		_send({"type": "DISCARD", "cards": cards})

func _send(d: Dictionary) -> void:
	if _pending:
		return
	_pending = not CribGame.is_host   # the guest waits for the host's answer
	CribNet.act(d)

func _on_conn(text: String, connected: bool) -> void:
	conn_text = "" if connected else text
	_refresh()

func _leave() -> void:
	CribNet.cancel_or_leave()
	get_tree().change_scene_to_file("res://hub/Room.tscn")
