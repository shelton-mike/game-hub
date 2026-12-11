class_name CribBoard
extends Control
## The pegging board: for each player a track of 120 holes (out along the top
## row, back along the bottom row) plus the 121 game hole, with a front peg and
## a back peg showing the last points scored.

const WOOD := Color("#7a4e2c")
const WOOD_EDGE := Color("#a8754a")
const HOLE := Color("#3a2414")
const INK := Color("#f3efe6")
const ME := Color("#f2b84b")
const THEM := Color("#5fb3e8")

var names: Array = ["", ""]    # [opponent, me]
var scores: Array = [0, 0]
var backs: Array = [0, 0]
var dealer_index := -1         # 0 = opponent deals, 1 = I deal

func set_state(n: Array, s: Array, b: Array, dealer: int) -> void:
	names = n
	scores = s
	backs = b
	dealer_index = dealer
	queue_redraw()

func _draw() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = WOOD
	sb.border_color = WOOD_EDGE
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	var block := (size.y - 16) / 2.0
	for i in 2:
		_track(i, 8 + i * block, block)

func _track(i: int, top: float, h: float) -> void:
	var font := ThemeDB.fallback_font
	var col: Color = THEM if i == 0 else ME
	var label := "%s%s" % [names[i], "  (deals)" if dealer_index == i else ""]
	draw_string(font, Vector2(18, top + 24), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 140, 22, INK)
	draw_string(font, Vector2(size.x - 18 - 90, top + 26), str(scores[i]),
		HORIZONTAL_ALIGNMENT_RIGHT, 90, 28, col)
	var row1 := top + h * 0.56
	var row2 := top + h * 0.83
	for n in range(1, 121):
		draw_circle(_hole(n, row1, row2), 2.6, HOLE)
	draw_circle(_hole(0, row1, row2), 4.0, HOLE)
	draw_circle(_hole(121, row1, row2), 5.0, HOLE)
	var front: int = scores[i]
	var back: int = backs[i]
	if back != front:
		draw_circle(_hole(back, row1, row2), 5.5, col.darkened(0.35))
	draw_circle(_hole(front, row1, row2), 7.5, col)
	draw_arc(_hole(front, row1, row2), 7.5, 0, TAU, 20, col.lightened(0.4), 1.5, true)

## Position of hole n (0 = start, 1..60 top row left to right,
## 61..120 bottom row right to left, 121 = game hole).
func _hole(n: int, row1: float, row2: float) -> Vector2:
	var left := 34.0
	var width := size.x - left - 18.0
	var step := width / 65.6          # 59 steps + 11 group gaps of 0.6 step
	if n <= 0:
		return Vector2(14, row1)
	if n >= 121:
		return Vector2(14, row2)
	var idx := n - 1 if n <= 60 else 120 - n
	var x := left + idx * step + floori(idx / 5.0) * step * 0.6
	return Vector2(x, row1 if n <= 60 else row2)
