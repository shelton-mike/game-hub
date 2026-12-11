class_name SeqBoardCell
extends TextureButton

var highlight_rect: ColorRect
var chip_sprite: TextureRect
var locked_ring: TextureRect

func _init() -> void:
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED

	highlight_rect = ColorRect.new()
	highlight_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	highlight_rect.visible = false
	add_child(highlight_rect)

	chip_sprite = TextureRect.new()
	chip_sprite.set_anchors_preset(Control.PRESET_FULL_RECT)
	chip_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chip_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chip_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip_sprite.visible = false
	add_child(chip_sprite)

	locked_ring = TextureRect.new()
	locked_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	locked_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	locked_ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	locked_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	locked_ring.texture = SeqAssets.textures["LOCKED_RING"]
	locked_ring.visible = false
	add_child(locked_ring)

func set_card_code(code: String) -> void:
	if SeqAssets.textures.has(code):
		texture_normal = SeqAssets.textures[code]

func update_visuals(chip_owner: int, is_locked: bool, highlight_mode: int) -> void:
	# highlight_mode: 0 = none, 1 = selected card (green), 2 = show-all hand locations (amber)
	if highlight_mode == 1:
		highlight_rect.visible = true
		highlight_rect.color = Color(0.15, 0.95, 0.30, 0.45)
	elif highlight_mode == 2:
		highlight_rect.visible = true
		highlight_rect.color = Color(1.0, 0.78, 0.10, 0.42)
	else:
		highlight_rect.visible = false

	if chip_owner == SeqGame.Chip.PLAYER_1:
		chip_sprite.texture = SeqAssets.textures["CHIP_1"]
		chip_sprite.visible = true
	elif chip_owner == SeqGame.Chip.PLAYER_2:
		chip_sprite.texture = SeqAssets.textures["CHIP_2"]
		chip_sprite.visible = true
	else:
		chip_sprite.visible = false

	locked_ring.visible = is_locked and (chip_owner == SeqGame.Chip.PLAYER_1 or chip_owner == SeqGame.Chip.PLAYER_2)
