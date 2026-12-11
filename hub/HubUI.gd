class_name HubUI
## Small helpers so all hub screens share one look (720x1280 portrait).

const BG := Color("#14233a")
const PANEL := Color("#1d3050")
const INK := Color("#f3efe6")
const MUTED := Color("#9fb0c8")
const ACCENT := Color("#f2b84b")
const DANGER := Color("#e8687a")

static func background(parent: Control) -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)

## A centred, scrollable column with side margins. Returns the VBox to fill.
static func column(parent: Control, separation: int = 22) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	margin.add_theme_constant_override("margin_top", 70)
	margin.add_theme_constant_override("margin_bottom", 60)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	margin.add_child(box)
	return box

static func label(text: String, size: int = 30, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func title(text: String) -> Label:
	var l := label(text, 58, INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

static func _box(color: Color, radius: int = 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	return s

static func button(text: String, primary: bool = false, height: int = 104) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", 32 if primary else 29)
	var base := ACCENT if primary else PANEL
	var ink := Color("#1a1306") if primary else INK
	b.add_theme_stylebox_override("normal", _box(base))
	b.add_theme_stylebox_override("hover", _box(base.lightened(0.08)))
	b.add_theme_stylebox_override("pressed", _box(base.darkened(0.15)))
	b.add_theme_stylebox_override("disabled", _box(base.darkened(0.35)))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0)))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, ink)
	b.add_theme_color_override("font_disabled_color", ink.darkened(0.4) if primary else MUTED)
	return b

static func input(placeholder: String, secret: bool = false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.custom_minimum_size = Vector2(0, 92)
	e.add_theme_font_size_override("font_size", 30)
	e.add_theme_stylebox_override("normal", _box(Color("#0e1a2c")))
	e.add_theme_stylebox_override("focus", _box(Color("#0e1a2c")))
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("font_placeholder_color", MUTED)
	return e

static func card(color: Color = PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _box(color, 22)
	s.content_margin_left = 30
	s.content_margin_right = 30
	s.content_margin_top = 26
	s.content_margin_bottom = 26
	p.add_theme_stylebox_override("panel", s)
	return p

static func status(text: String = "") -> Label:
	var l := label(text, 27, MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
