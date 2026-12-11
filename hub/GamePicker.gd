extends Control
## Choose a game. Every game in Games.LIST gets one tappable tile; the tiles
## share the screen's height so all of them show without scrolling.

func _ready() -> void:
	HubUI.background(self)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	margin.add_child(box)

	var top := HBoxContainer.new()
	var hi := HubUI.label("Hi, %s" % Online.username(), 32)
	hi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hi.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sw := HubUI.button("Switch player", false, 72)
	sw.custom_minimum_size.x = 230
	sw.pressed.connect(_switch)
	top.add_child(hi)
	top.add_child(sw)
	box.add_child(top)
	box.add_child(HubUI.label("Pick a game", 48))

	for g in Games.LIST:
		box.add_child(_tile(g))

## One game: a coloured badge with its initial, its name, players and blurb.
func _tile(g: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 180)
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.disabled = not g.ready
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var s := StyleBoxFlat.new()
		s.set_corner_radius_all(22)
		match st:
			"hover": s.bg_color = HubUI.PANEL.lightened(0.06)
			"pressed": s.bg_color = HubUI.PANEL.darkened(0.15)
			"disabled": s.bg_color = HubUI.PANEL.darkened(0.3)
			"focus": s.bg_color = Color(0, 0, 0, 0)
			_: s.bg_color = HubUI.PANEL
		s.border_color = g.color
		s.border_width_left = 10
		b.add_theme_stylebox_override(st, s)
	b.pressed.connect(Hub.open_game.bind(g.id))

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 30)
	m.add_theme_constant_override("margin_right", 22)
	m.add_theme_constant_override("margin_top", 16)
	m.add_theme_constant_override("margin_bottom", 16)
	b.add_child(m)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 24)
	m.add_child(row)

	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(104, 104)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bs := StyleBoxFlat.new()
	bs.bg_color = g.color
	bs.set_corner_radius_all(24)
	badge.add_theme_stylebox_override("panel", bs)
	var letter := HubUI.label(str(g.name).substr(0, 1), 56, HubUI.BG)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(letter)
	row.add_child(badge)

	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 4)
	row.add_child(text)
	text.add_child(HubUI.label(g.name, 36))
	text.add_child(HubUI.label(g.players if g.ready else "Coming soon", 23, g.color))
	text.add_child(HubUI.label(g.blurb, 23, HubUI.MUTED))

	var go := HubUI.label("›", 64, HubUI.MUTED)
	go.autowrap_mode = TextServer.AUTOWRAP_OFF
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(go)

	for n in [letter, go]:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l in text.get_children():
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _switch() -> void:
	await Online.sign_out()
	Hub.to_login()
