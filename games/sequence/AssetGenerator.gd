extends Node

var textures: Dictionary = {}
var sounds: Dictionary = {}

func _ready() -> void:
	_generate_all_textures()
	_generate_all_sounds()

func _generate_all_textures() -> void:
	var suits: Array[String] = ["S", "H", "D", "C"]
	var ranks: Array[String] = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]

	for s in suits:
		for r in ranks:
			var code: String = r + s
			textures[code] = _draw_card_texture(r, s)

	textures["FREE"] = _draw_free_texture()
	textures["CHIP_1"] = _draw_chip_texture(Color("#1565C0"), Color("#64B5F6")) # Blue chip
	textures["CHIP_2"] = _draw_chip_texture(Color("#C62828"), Color("#EF9A9A")) # Red chip
	textures["LOCKED_RING"] = _draw_locked_ring_texture()

func _draw_card_texture(rank: String, suit: String) -> ImageTexture:
	var w := 128
	var h := 160
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)

	# Four-color deck palette for instant readability on small screens
	var suit_color := Color.BLACK
	var bg_tint := Color("#FFFFFF")
	match suit:
		"S":
			suit_color = Color("#111111") # Deep Black Spades
			bg_tint = Color("#F5F6F8")
		"H":
			suit_color = Color("#D50000") # Vivid Red Hearts
			bg_tint = Color("#FFF5F5")
		"D":
			suit_color = Color("#0055FF") # Royal Blue Diamonds
			bg_tint = Color("#F2F7FF")
		"C":
			suit_color = Color("#007A33") # Emerald Green Clubs
			bg_tint = Color("#F2FBF5")

	# Card background & bold border
	img.fill(bg_tint)
	_draw_rect_border(img, 0, 0, w, h, Color("#333333"), 4)

	# Special badge strip for Jacks
	if rank == "J":
		var is_two_eyed := (suit == "D" or suit == "C")
		var banner_col := Color("#2E7D32") if is_two_eyed else Color("#B71C1C")
		_fill_rect(img, 6, 6, w - 12, 24, banner_col)

	# Draw bold geometric suit emblem in center
	var cx := w / 2
	var cy := h / 2 + 12
	match suit:
		"S": _draw_spade(img, cx, cy, 34, suit_color)
		"H": _draw_heart(img, cx, cy, 34, suit_color)
		"D": _draw_diamond(img, cx, cy, 36, suit_color)
		"C": _draw_club(img, cx, cy, 34, suit_color)

	# Draw crisp pixel-block rank in top-left corner
	_draw_rank_glyph(img, rank, 14, 14 if rank != "J" else 34, suit_color)
	return ImageTexture.create_from_image(img)

func _draw_free_texture() -> ImageTexture:
	var img := Image.create(128, 160, false, Image.FORMAT_RGBA8)
	img.fill(Color("#311B92"))
	_draw_rect_border(img, 0, 0, 128, 160, Color("#FFD600"), 6)
	_draw_diamond(img, 64, 80, 42, Color("#FFD600"))
	_draw_diamond(img, 64, 80, 22, Color("#FFFFFF"))
	return ImageTexture.create_from_image(img)

func _draw_chip_texture(fill_col: Color, rim_col: Color) -> ImageTexture:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(64, 64)
	for y in range(size):
		for x in range(size):
			var dist := center.distance_to(Vector2(x, y))
			if dist <= 52.0:
				if dist >= 40.0:
					img.set_pixel(x, y, rim_col)
				elif dist >= 34.0:
					img.set_pixel(x, y, Color.WHITE)
				else:
					img.set_pixel(x, y, fill_col)
	return ImageTexture.create_from_image(img)

func _draw_locked_ring_texture() -> ImageTexture:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(64, 64)
	for y in range(size):
		for x in range(size):
			var dist := center.distance_to(Vector2(x, y))
			if dist >= 50.0 and dist <= 60.0:
				img.set_pixel(x, y, Color("#FFD600"))
	return ImageTexture.create_from_image(img)

# --- Geometric Suit & Rank Primitives ---

func _fill_rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for y in range(max(0, y0), min(img.get_height(), y0 + h)):
		for x in range(max(0, x0), min(img.get_width(), x0 + w)):
			img.set_pixel(x, y, col)

func _draw_rect_border(img: Image, x0: int, y0: int, w: int, h: int, col: Color, thick: int) -> void:
	_fill_rect(img, x0, y0, w, thick, col)
	_fill_rect(img, x0, y0 + h - thick, w, thick, col)
	_fill_rect(img, x0, y0, thick, h, col)
	_fill_rect(img, x0 + w - thick, y0, thick, h, col)

func _fill_circle(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if Vector2(x - cx, y - cy).length() <= r:
				if x >= 0 and x < img.get_width() and y >= 0 and y < img.get_height():
					img.set_pixel(x, y, col)

func _draw_diamond(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	for dy in range(-r, r + 1):
		var span: int = r - absi(dy)
		_fill_rect(img, cx - span, cy + dy, span * 2 + 1, 1, col)

func _draw_heart(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var lobe: int = int(r * 0.52)
	_fill_circle(img, cx - lobe + 2, cy - int(r * 0.25), lobe, col)
	_fill_circle(img, cx + lobe - 2, cy - int(r * 0.25), lobe, col)
	for dy in range(0, r + 4):
		var span: int = int((r - dy) * 0.95)
		if span > 0:
			_fill_rect(img, cx - span, cy - int(r * 0.1) + dy, span * 2, 1, col)

func _draw_spade(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var lobe: int = int(r * 0.48)
	for dy in range(0, r):
		var span: int = int(dy * 0.95)
		_fill_rect(img, cx - span, cy - r + dy, span * 2 + 1, 1, col)
	_fill_circle(img, cx - lobe + 2, cy + int(r * 0.12), lobe, col)
	_fill_circle(img, cx + lobe - 2, cy + int(r * 0.12), lobe, col)
	_fill_rect(img, cx - 5, cy + int(r * 0.2), 10, int(r * 0.75), col)
	_fill_rect(img, cx - 14, cy + int(r * 0.8), 28, 6, col)

func _draw_club(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var lobe := int(r * 0.44)
	_fill_circle(img, cx, cy - int(r * 0.42), lobe, col)
	_fill_circle(img, cx - int(r * 0.45), cy + int(r * 0.15), lobe, col)
	_fill_circle(img, cx + int(r * 0.45), cy + int(r * 0.15), lobe, col)
	_fill_rect(img, cx - 5, cy + int(r * 0.15), 10, int(r * 0.8), col)
	_fill_rect(img, cx - 14, cy + int(r * 0.8), 28, 6, col)

func _draw_rank_glyph(img: Image, rank: String, x0: int, y0: int, col: Color) -> void:
	# 5x7 crisp bitmap patterns scaled 5x for bold readability
	var glyphs := {
		"2": ["11110","00001","00110","01000","10000","10000","11111"],
		"3": ["11110","00001","00001","01110","00001","00001","11110"],
		"4": ["10010","10010","10010","11111","00010","00010","00010"],
		"5": ["11111","10000","11110","00001","00001","10001","01110"],
		"6": ["01110","10000","11110","10001","10001","10001","01110"],
		"7": ["11111","00001","00010","00100","01000","01000","01000"],
		"8": ["01110","10001","10001","01110","10001","10001","01110"],
		"9": ["01110","10001","10001","01111","00001","00001","01110"],
		"10":["10011","10101","10101","10101","10101","10101","10011"],
		"J": ["00111","00010","00010","00010","10010","10010","01100"],
		"Q": ["01110","10001","10001","10001","10101","10010","01101"],
		"K": ["10001","10010","10100","11000","10100","10010","10001"],
		"A": ["01110","10001","10001","11111","10001","10001","10001"]
	}
	var rows: Array = glyphs.get(rank, [])
	var px := 5
	for r_idx in range(rows.size()):
		var line: String = rows[r_idx]
		for c_idx in range(line.length()):
			if line[c_idx] == "1":
				_fill_rect(img, x0 + c_idx * px, y0 + r_idx * px, px, px, col)

# --- Procedural WAV Tone Generator (Zero External Audio Files Needed) ---

func _generate_all_sounds() -> void:
	sounds["SELECT"] = _make_tone(620.0, 0.045, 0.25)
	sounds["PLACE"] = _make_tone(340.0, 0.08, 0.45)
	sounds["REMOVE"] = _make_tone(210.0, 0.14, 0.45)
	sounds["TURN"] = _make_tone(520.0, 0.11, 0.30)
	sounds["ERROR"] = _make_tone(135.0, 0.18, 0.45)
	sounds["SEQUENCE"] = _make_chord([523.25, 659.25, 783.99], 0.35, 0.40)
	sounds["VICTORY"] = _make_chord([523.25, 659.25, 783.99, 1046.50], 0.65, 0.45)

func _make_tone(freq: float, duration: float, volume: float) -> AudioStreamWAV:
	return _make_chord([freq], duration, volume)

func _make_chord(freqs: Array, duration: float, volume: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(mix_rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)

	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var env := 1.0 - (float(i) / float(sample_count)) # Smooth fade out
		var wave := 0.0
		for f in freqs:
			wave += sin(TAU * float(f) * t)
		wave = (wave / float(freqs.size())) * volume * env
		var sample_int := int(clampf(wave, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample_int)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = data
	return wav
