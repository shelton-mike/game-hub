extends PanelContainer
class_name PigsHogCallModal

const CHOICES := [
	[PigsGame.PigPos.SIDE_NO_DOT, "Side (Any)"],
	[PigsGame.PigPos.RAZORBACK, "Razorback"],
	[PigsGame.PigPos.TROTTER, "Trotter"],
	[PigsGame.PigPos.SNOUTER, "Snouter"],
	[PigsGame.PigPos.LEANING_JOWLER, "Leaning Jowler"]
]

const QUICK_PRESETS := [
	["Razorback\n(+/- 10)", PigsGame.PigPos.RAZORBACK, PigsGame.PigPos.SIDE_NO_DOT],
	["Trotter\n(+/- 10)", PigsGame.PigPos.TROTTER, PigsGame.PigPos.SIDE_NO_DOT],
	["Dbl Razor\n(+/- 40)", PigsGame.PigPos.RAZORBACK, PigsGame.PigPos.RAZORBACK],
	["Sider\n(+/- 2)", PigsGame.PigPos.SIDE_NO_DOT, PigsGame.PigPos.SIDE_NO_DOT]
]

var selected_p1: int = PigsGame.PigPos.RAZORBACK
var selected_p2: int = PigsGame.PigPos.SIDE_NO_DOT
var p1_buttons: Array[Button] = []
var p2_buttons: Array[Button] = []
var summary_label: Label

func _init() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.07, 0.96)
	style.set_content_margin_all(28)
	add_theme_stylebox_override("panel", style)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)

	var title := Label.new()
	title.text = "SOOEE! CALL THE ROLL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	v.add_child(title)

	var preset_lbl := Label.new()
	preset_lbl.text = "One-Tap Quick Calls:"
	preset_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preset_lbl.add_theme_font_size_override("font_size", 19)
	v.add_child(preset_lbl)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 10)
	v.add_child(preset_row)

	for preset in QUICK_PRESETS:
		var pb := Button.new()
		pb.text = preset[0]
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 72)
		pb.add_theme_font_size_override("font_size", 18)
		pb.modulate = Color(1.0, 0.90, 0.45)
		var p1_val: int = preset[1]
		var p2_val: int = preset[2]
		pb.pressed.connect(func(): _submit_call(p1_val, p2_val))
		preset_row.add_child(pb)

	var sub := Label.new()
	sub.text = "Or build a custom combo (either pig can match):"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 19)
	v.add_child(sub)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	v.add_child(cols)

	p1_buttons = _build_column(cols, "ONE PIG", true)
	p2_buttons = _build_column(cols, "OTHER PIG", false)

	summary_label = Label.new()
	summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.add_theme_font_size_override("font_size", 24)
	summary_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	v.add_child(summary_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	v.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "CANCEL"
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.custom_minimum_size = Vector2(0, 76)
	cancel_btn.add_theme_font_size_override("font_size", 24)
	cancel_btn.pressed.connect(func(): visible = false)
	btn_row.add_child(cancel_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "CALL SOOEE!"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(0, 76)
	confirm_btn.add_theme_font_size_override("font_size", 24)
	confirm_btn.pressed.connect(func(): _submit_call(selected_p1, selected_p2))
	btn_row.add_child(confirm_btn)

	_refresh_selection()

func open_modal() -> void:
	selected_p1 = PigsGame.PigPos.RAZORBACK
	selected_p2 = PigsGame.PigPos.SIDE_NO_DOT
	_refresh_selection()
	visible = true

func _build_column(parent: Control, header: String, is_pig_1: bool) -> Array[Button]:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	parent.add_child(col)

	var lbl := Label.new()
	lbl.text = header
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22)
	col.add_child(lbl)

	var btns: Array[Button] = []
	for entry in CHOICES:
		var pos_id: int = entry[0]
		var b := Button.new()
		b.text = entry[1]
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func():
			if is_pig_1:
				selected_p1 = pos_id
			else:
				selected_p2 = pos_id
			_refresh_selection()
		)
		col.add_child(b)
		btns.append(b)
	return btns

func _refresh_selection() -> void:
	for i in range(CHOICES.size()):
		var pos_id: int = CHOICES[i][0]
		p1_buttons[i].modulate = Color(0.55, 1.0, 0.65) if pos_id == selected_p1 else Color.WHITE
		p2_buttons[i].modulate = Color(0.55, 1.0, 0.65) if pos_id == selected_p2 else Color.WHITE

	var base_pts := 0
	if selected_p1 == selected_p2:
		base_pts = PigsGame.DOUBLE_POINTS[selected_p1]
	else:
		base_pts = PigsGame.SINGLE_POINTS[selected_p1] + PigsGame.SINGLE_POINTS[selected_p2]

	var swing := base_pts * 2
	summary_label.text = "Call: %s\nStake: +/- %d pts (2x %d)" % [
		PigsGame.format_combo_name(selected_p1, selected_p2), swing, base_pts
	]

func _submit_call(p1: int, p2: int) -> void:
	visible = false
	PigsGame.request_hog_call(p1, p2)
