class_name CribCard
extends Control
## One playing card, drawn in code (no image files). card = -1 draws the back.

signal pressed(card: int)

const FACE := Color("#fbf8f1")
const EDGE := Color("#c9c1b0")
const RED := Color("#c8323c")
const BLACK := Color("#1d1d24")
const BACK := Color("#7a2e3a")
const SELECT := Color("#f2b84b")

var card := -1
var selected := false
var dim := false
var glow := false        # e.g. the starter card in the show

static func make(c: int, sz: Vector2) -> CribCard:
	var k := CribCard.new()
	k.card = c
	k.custom_minimum_size = sz
	k.size = sz
	k.mouse_filter = Control.MOUSE_FILTER_STOP
	return k

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(card)
		accept_event()

func _draw() -> void:
	var w := size.x
	var h := size.y
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(int(w * 0.09))
	sb.anti_aliasing = true
	if card < 0:
		sb.bg_color = BACK
		sb.border_color = Color("#f3efe6")
		sb.set_border_width_all(maxi(2, int(w * 0.05)))
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var inset := w * 0.14
		var c := Vector2(w / 2, h / 2)
		var r := Vector2(w / 2 - inset, h / 2 - inset)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r.y), c + Vector2(r.x, 0),
			c + Vector2(0, r.y), c + Vector2(-r.x, 0)]), BACK.lightened(0.18))
		return
	sb.bg_color = FACE
	sb.border_color = SELECT if selected or glow else EDGE
	sb.set_border_width_all(maxi(4, int(w * 0.06)) if (selected or glow) else 2)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	var col := RED if CribScore.is_red(card) else BLACK
	var font := ThemeDB.fallback_font
	var fs := int(w * 0.30)
	var pad := w * 0.09
	draw_string(font, Vector2(pad, pad + fs * 0.85), CribScore.name(card),
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	_suit(Vector2(pad + fs * 0.32, pad + fs * 1.45), fs * 0.32, col)
	_suit(Vector2(w * 0.58, h * 0.64), w * 0.24, col)
	if dim:
		var shade := StyleBoxFlat.new()
		shade.bg_color = Color(0.05, 0.08, 0.14, 0.55)
		shade.set_corner_radius_all(int(w * 0.09))
		draw_style_box(shade, Rect2(Vector2.ZERO, size))

func _suit(c: Vector2, r: float, col: Color) -> void:
	match CribScore.suit(card):
		0: # spade
			draw_circle(c + Vector2(-0.48 * r, 0.18 * r), 0.52 * r, col)
			draw_circle(c + Vector2(0.48 * r, 0.18 * r), 0.52 * r, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.98 * r, 0.12 * r),
				c + Vector2(0.98 * r, 0.12 * r), c + Vector2(0, -r)]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, 0.2 * r),
				c + Vector2(0.38 * r, r), c + Vector2(-0.38 * r, r)]), col)
		1: # heart
			draw_circle(c + Vector2(-0.48 * r, -0.28 * r), 0.54 * r, col)
			draw_circle(c + Vector2(0.48 * r, -0.28 * r), 0.54 * r, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-1.0 * r, -0.12 * r),
				c + Vector2(1.0 * r, -0.12 * r), c + Vector2(0, r)]), col)
		2: # diamond
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(0.75 * r, 0),
				c + Vector2(0, r), c + Vector2(-0.75 * r, 0)]), col)
		3: # club
			draw_circle(c + Vector2(0, -0.45 * r), 0.42 * r, col)
			draw_circle(c + Vector2(-0.48 * r, 0.12 * r), 0.42 * r, col)
			draw_circle(c + Vector2(0.48 * r, 0.12 * r), 0.42 * r, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.1 * r),
				c + Vector2(0.32 * r, r), c + Vector2(-0.32 * r, r)]), col)
