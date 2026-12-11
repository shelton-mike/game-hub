extends Control

@onready var board_grid: GridContainer = $BoardGrid

const MIN_ZOOM := 1.0
const MAX_ZOOM := 2.6

var touch_points: Dictionary = {}
var start_zoom := 1.0
var start_pinch_dist := 0.0
var is_dragging := false

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	resized.connect(_fit_board_to_viewport)
	call_deferred("_fit_board_to_viewport")

func _fit_board_to_viewport() -> void:
	var vp_size := get_viewport_rect().size
	var avail_w := size.x if size.x > 50.0 else vp_size.x - 32.0
	var avail_h := size.y if size.y > 50.0 else vp_size.y * 0.62
	var side := minf(avail_w, avail_h)

	board_grid.size = Vector2(side, side)
	board_grid.scale = Vector2.ONE
	board_grid.position = Vector2((avail_w - side) * 0.5, maxf(0.0, (avail_h - side) * 0.5))

func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			if not get_global_rect().has_point(event.position):
				return
			touch_points[event.index] = event.position
			if touch_points.size() == 2:
				is_dragging = true
				var pts := touch_points.values()
				start_pinch_dist = pts[0].distance_to(pts[1])
				start_zoom = board_grid.scale.x
		else:
			touch_points.erase(event.index)
			if touch_points.is_empty():
				is_dragging = false
			elif touch_points.size() == 1:
				start_pinch_dist = 0.0

	elif event is InputEventScreenDrag and touch_points.has(event.index):
		touch_points[event.index] = event.position

		if touch_points.size() == 2:
			is_dragging = true
			var pts := touch_points.values()
			var current_dist: float = pts[0].distance_to(pts[1])
			if start_pinch_dist > 10.0:
				var pinch_center_global: Vector2 = (pts[0] + pts[1]) * 0.5
				var target_zoom := clampf(start_zoom * (current_dist / start_pinch_dist), MIN_ZOOM, MAX_ZOOM)
				_zoom_at_point(target_zoom, pinch_center_global)
			get_viewport().set_input_as_handled()

		elif touch_points.size() == 1 and board_grid.scale.x > MIN_ZOOM + 0.01:
			if event.relative.length() > 2.0 or is_dragging:
				is_dragging = true
				board_grid.position += event.relative
				_clamp_board_position()
				get_viewport().set_input_as_handled()

func _zoom_at_point(new_zoom: float, global_focus: Vector2) -> void:
	var local_focus := global_focus - global_position
	var board_point := (local_focus - board_grid.position) / board_grid.scale.x

	board_grid.scale = Vector2(new_zoom, new_zoom)
	board_grid.position = local_focus - board_point * new_zoom
	_clamp_board_position()

func _clamp_board_position() -> void:
	var scaled_size := board_grid.size * board_grid.scale.x
	if scaled_size.x <= size.x:
		board_grid.position.x = (size.x - scaled_size.x) * 0.5
	else:
		board_grid.position.x = clampf(board_grid.position.x, size.x - scaled_size.x, 0.0)

	if scaled_size.y <= size.y:
		board_grid.position.y = (size.y - scaled_size.y) * 0.5
	else:
		board_grid.position.y = clampf(board_grid.position.y, size.y - scaled_size.y, 0.0)
