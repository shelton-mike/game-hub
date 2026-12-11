extends PanelContainer
class_name PigsRenderer

signal roll_finished

var canvas: Control
var name_label: Label
var current_pose: int = 0
var target_pose: int = 0
var target_title: String = "Side (Plain)"

var is_rolling: bool = false
var roll_timer: float = 0.0
var roll_duration: float = 0.55
var spin_angle: float = 0.0
var bounce_offset: Vector2 = Vector2.ZERO
var pose_flicker_timer: float = 0.0
var spin_dir: float = 1.0

func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.97, 0.94, 0.89)
	style.border_color = Color(0.82, 0.76, 0.66)
	style.set_border_width_all(3)
	style.set_corner_radius_all(20)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	add_theme_stylebox_override("panel", style)

	var inner := VBoxContainer.new()
	add_child(inner)

	canvas = Control.new()
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.draw.connect(_on_canvas_draw)
	inner.add_child(canvas)

	name_label = Label.new()
	name_label.text = "Side (Plain)"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", Color(0.18, 0.16, 0.15))
	inner.add_child(name_label)

func set_pose(pose: int, pose_title: String, animate: bool = true) -> void:
	target_pose = pose
	target_title = pose_title

	if not animate:
		is_rolling = false
		current_pose = pose
		spin_angle = 0.0
		bounce_offset = Vector2.ZERO
		name_label.text = pose_title
		canvas.queue_redraw()
		return

	is_rolling = true
	roll_timer = 0.0
	roll_duration = randf_range(0.45, 0.65)
	pose_flicker_timer = 0.0
	spin_dir = -1.0 if randf() < 0.5 else 1.0
	name_label.text = "Rolling..."
	canvas.queue_redraw()

func _process(delta: float) -> void:
	if not is_rolling:
		return

	roll_timer += delta
	pose_flicker_timer += delta
	var t := clampf(roll_timer / roll_duration, 0.0, 1.0)

	var speed := lerpf(24.0, 3.0, t)
	spin_angle += spin_dir * speed * delta

	var bounce_wave := absf(sin(t * PI * 2.0)) * (1.0 - t)
	bounce_offset = Vector2(sin(t * PI * 3.0) * 10.0 * (1.0 - t), -bounce_wave * 42.0)

	if pose_flicker_timer >= 0.075:
		pose_flicker_timer = 0.0
		current_pose = randi() % 6

	if t >= 1.0:
		is_rolling = false
		current_pose = target_pose
		spin_angle = 0.0
		bounce_offset = Vector2.ZERO
		name_label.text = target_title
		canvas.queue_redraw()
		roll_finished.emit()
		return

	canvas.queue_redraw()

func _on_canvas_draw() -> void:
	var base_center := canvas.size * 0.5
	var center := base_center + bounce_offset

	var body_pink := Color(0.98, 0.65, 0.72)
	var shade_pink := Color(0.88, 0.50, 0.58)
	var snout_pink := Color(0.99, 0.74, 0.79)
	var highlight := Color(1.0, 0.88, 0.91, 0.75)
	var outline := Color(0.45, 0.18, 0.24)
	var shadow_col := Color(0.15, 0.12, 0.10, 0.16)

	var angle := 0.0
	var draw_dot := false
	var flat_side := false
	var is_upside_down := false

	match current_pose:
		PigsGame.PigPos.SIDE_NO_DOT:
			flat_side = true
		PigsGame.PigPos.SIDE_DOT:
			flat_side = true
			draw_dot = true
		PigsGame.PigPos.RAZORBACK:
			angle = PI
			is_upside_down = true
		PigsGame.PigPos.TROTTER:
			angle = 0.0
		PigsGame.PigPos.SNOUTER:
			angle = deg_to_rad(54.0)
		PigsGame.PigPos.LEANING_JOWLER:
			angle = deg_to_rad(78.0)

	if is_rolling:
		angle += spin_angle

	# Ground drop shadow (shrinks slightly as pig bounces higher)
	var height_ratio := clampf(absf(bounce_offset.y) / 45.0, 0.0, 1.0)
	var shadow_scale := lerpf(1.0, 0.55, height_ratio)
	canvas.draw_set_transform(base_center + Vector2(0, 56), 0.0, Vector2(shadow_scale, 0.32 * shadow_scale))
	canvas.draw_circle(Vector2.ZERO, 54.0, shadow_col)

	var scale_factor := 1.0 + (absf(bounce_offset.y) / 180.0) if is_rolling else 1.0
	canvas.draw_set_transform(center, angle, Vector2(scale_factor, scale_factor))

	if flat_side:
		_draw_side_pig(body_pink, shade_pink, snout_pink, highlight, outline, draw_dot)
	else:
		_draw_profile_pig(body_pink, shade_pink, snout_pink, highlight, outline, is_upside_down)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_side_pig(body_pink: Color, shade_pink: Color, snout_pink: Color, highlight: Color, outline: Color, draw_dot: bool) -> void:
	# Tucked legs peeking out on bottom side
	for lx in [-24.0, 14.0]:
		_draw_capsule(Vector2(lx, 32.0), Vector2(lx + 4.0, 46.0), 6.5, shade_pink, outline)

	# Curly tail on left
	canvas.draw_arc(Vector2(-54, -4), 9.0, 0.2, TAU * 0.9, 18, outline, 3.0)

	# Oval plump body
	var body_pts := _make_oval_points(Vector2(-4, 0), 50.0, 38.0, 32)
	canvas.draw_colored_polygon(body_pts, body_pink)
	_draw_closed_polyline(body_pts, outline, 3.0)

	# Belly shading crescent
	var shade_pts := _make_oval_points(Vector2(-4, 10), 42.0, 22.0, 24)
	canvas.draw_colored_polygon(shade_pts, shade_pink)

	# Plastic sheen highlight
	var gloss_pts := _make_oval_points(Vector2(-12, -18), 24.0, 7.0, 18)
	canvas.draw_colored_polygon(gloss_pts, highlight)

	# Snout pointing right
	var snout_pts := _make_oval_points(Vector2(48, 2), 14.0, 16.0, 20)
	canvas.draw_colored_polygon(snout_pts, snout_pink)
	_draw_closed_polyline(snout_pts, outline, 3.0)
	canvas.draw_circle(Vector2(51, -3), 2.5, outline)
	canvas.draw_circle(Vector2(51, 7), 2.5, outline)

	# Floppy triangular ear
	var ear := PackedVector2Array([Vector2(16, -24), Vector2(32, -16), Vector2(18, -6)])
	canvas.draw_colored_polygon(ear, shade_pink)
	_draw_closed_polyline(ear, outline, 2.5)

	# Eye
	canvas.draw_circle(Vector2(31, -8), 3.0, outline)

	# Official "Dot" stamp on flank
	if draw_dot:
		canvas.draw_circle(Vector2(-8, 2), 8.5, Color(0.14, 0.14, 0.16))
		canvas.draw_circle(Vector2(-10, 0), 2.2, Color(0.45, 0.45, 0.50))

func _draw_profile_pig(body_pink: Color, shade_pink: Color, snout_pink: Color, highlight: Color, outline: Color, is_upside_down: bool) -> void:
	# Back legs (drawn behind body for depth)
	_draw_leg(Vector2(-28, 16), shade_pink, outline)
	_draw_leg(Vector2(18, 16), shade_pink, outline)

	# Curly tail
	canvas.draw_arc(Vector2(-52, -12), 9.5, 0.0, TAU * 0.88, 18, outline, 3.0)

	# Rounded torso
	var torso := _make_oval_points(Vector2(-4, -2), 48.0, 29.0, 32)
	canvas.draw_colored_polygon(torso, body_pink)
	_draw_closed_polyline(torso, outline, 3.0)

	# Underbelly shadow
	var belly := _make_oval_points(Vector2(-4, 11), 38.0, 12.0, 24)
	canvas.draw_colored_polygon(belly, shade_pink)

	# Front legs (in foreground)
	_draw_leg(Vector2(-20, 18), body_pink, outline)
	_draw_leg(Vector2(26, 18), body_pink, outline)

	# Head
	var head := _make_oval_points(Vector2(40, -6), 24.0, 22.0, 26)
	canvas.draw_colored_polygon(head, body_pink)
	_draw_closed_polyline(head, outline, 3.0)

	# Snout disc
	var snout := _make_oval_points(Vector2(62, -2), 9.0, 13.0, 18)
	canvas.draw_colored_polygon(snout, snout_pink)
	_draw_closed_polyline(snout, outline, 3.0)
	canvas.draw_circle(Vector2(64, -6), 2.2, outline)
	canvas.draw_circle(Vector2(64, 2), 2.2, outline)

	# Plastic highlight along spine
	var sheen_y := 14.0 if is_upside_down else -19.0
	var sheen := _make_oval_points(Vector2(-6, sheen_y), 26.0, 5.0, 18)
	canvas.draw_colored_polygon(sheen, highlight)

	# Ear & Eye
	var ear := PackedVector2Array([Vector2(26, -24), Vector2(38, -32), Vector2(42, -16)])
	canvas.draw_colored_polygon(ear, shade_pink)
	_draw_closed_polyline(ear, outline, 2.5)

	canvas.draw_circle(Vector2(48, -10), 3.2, outline)
	canvas.draw_circle(Vector2(49, -11), 1.1, Color.WHITE)

func _draw_leg(top_pos: Vector2, fill: Color, outline: Color) -> void:
	var bot_pos := top_pos + Vector2(0, 22)
	_draw_capsule(top_pos, bot_pos, 6.0, fill, outline)
	# Dark cloven hoof tip
	canvas.draw_rect(Rect2(bot_pos.x - 5.5, bot_pos.y + 1, 11.0, 5.0), outline)

func _draw_capsule(p1: Vector2, p2: Vector2, radius: float, fill: Color, outline: Color) -> void:
	var rect := Rect2(p1.x - radius, p1.y, radius * 2.0, p2.y - p1.y)
	canvas.draw_rect(rect, fill)
	canvas.draw_circle(p1, radius, fill)
	canvas.draw_circle(p2, radius, fill)
	canvas.draw_line(Vector2(p1.x - radius, p1.y), Vector2(p2.x - radius, p2.y), outline, 2.5)
	canvas.draw_line(Vector2(p1.x + radius, p1.y), Vector2(p2.x + radius, p2.y), outline, 2.5)
	canvas.draw_arc(p2, radius, 0.0, PI, 12, outline, 2.5)

func _make_oval_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segments):
		var theta := (float(i) / float(segments)) * TAU
		pts.append(center + Vector2(cos(theta) * rx, sin(theta) * ry))
	return pts

func _draw_closed_polyline(pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.is_empty():
		return
	var loop := pts.duplicate()
	loop.append(pts[0])
	canvas.draw_polyline(loop, color, width, true)
