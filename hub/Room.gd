extends Control
## Shared online room screen: open a room, join by code, quick match,
## or play on one phone. Works for any game whose net script offers
## host_game / join_game / quick_match / start_single_phone / cancel_or_leave
## and the connection_status_changed + match_ready signals.

var net: Node
var game: Dictionary
var choices: VBoxContainer
var waiting: VBoxContainer
var code_lbl: Label
var code_edit: LineEdit
var status_lbl: Label

func _ready() -> void:
	game = Hub.current_game
	net = Hub.net()
	HubUI.background(self)
	var box := HubUI.column(self, 24)

	var back := HubUI.button("‹ Games", false, 76)
	back.custom_minimum_size.x = 200
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_back)
	box.add_child(back)
	box.add_child(HubUI.title(game.get("name", "Game")))
	box.add_child(HubUI.status("Playing as %s" % Online.username()))

	choices = VBoxContainer.new()
	choices.add_theme_constant_override("separation", 22)
	box.add_child(choices)

	var host := HubUI.button("Start a room", true)
	host.pressed.connect(func(): _start(func(): net.host_game()))
	choices.add_child(host)

	var join_card := HubUI.card()
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 14)
	join_card.add_child(jv)
	jv.add_child(HubUI.label("Join a friend's room", 30))
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 14)
	code_edit = HubUI.input("Code")
	code_edit.max_length = 4
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.add_theme_font_size_override("font_size", 40)
	code_edit.text_changed.connect(func(t):
		var c := code_edit.caret_column
		code_edit.text = t.to_upper()
		code_edit.caret_column = c)
	var jb := HubUI.button("Join", true, 92)
	jb.custom_minimum_size.x = 170
	jb.pressed.connect(_join)
	code_edit.text_submitted.connect(func(_t): _join())
	jrow.add_child(code_edit)
	jrow.add_child(jb)
	jv.add_child(jrow)
	choices.add_child(join_card)

	var quick := HubUI.button("Quick match with anyone")
	quick.pressed.connect(func(): _start(func(): net.quick_match()))
	choices.add_child(quick)
	var cpu := HubUI.button("Play the computer")
	cpu.pressed.connect(func(): net.start_vs_computer())
	cpu.visible = game.get("computer", false)
	choices.add_child(cpu)
	var single := HubUI.button("Two players, one phone")
	single.pressed.connect(func(): net.start_single_phone())
	single.visible = game.get("single", true)
	choices.add_child(single)

	waiting = VBoxContainer.new()
	waiting.add_theme_constant_override("separation", 22)
	waiting.visible = false
	box.add_child(waiting)
	var wc := HubUI.card()
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 6)
	wc.add_child(wv)
	var cap := HubUI.status("Room code")
	wv.add_child(cap)
	code_lbl = HubUI.label("", 110, HubUI.ACCENT)
	code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wv.add_child(code_lbl)
	wv.add_child(HubUI.status("Tell your friend this code"))
	waiting.add_child(wc)
	var cancel := HubUI.button("Cancel")
	cancel.pressed.connect(_cancel)
	waiting.add_child(cancel)

	status_lbl = HubUI.status()
	box.add_child(status_lbl)

	if net == null:
		status_lbl.text = "This game isn't online yet."
		choices.visible = false
		return
	net.connection_status_changed.connect(_on_status)
	net.match_ready.connect(_on_match_ready)
	Online.room_ready.connect(_on_room_ready)
	# Coming back from a game: make sure we are out of the old room.
	if Online.in_room():
		net.cancel_or_leave()

func _exit_tree() -> void:
	if net and net.connection_status_changed.is_connected(_on_status):
		net.connection_status_changed.disconnect(_on_status)
		net.match_ready.disconnect(_on_match_ready)
	if Online.room_ready.is_connected(_on_room_ready):
		Online.room_ready.disconnect(_on_room_ready)

func _start(action: Callable) -> void:
	_show_waiting(true, "")
	action.call()

func _join() -> void:
	var code := code_edit.text.strip_edges()
	if code.length() != 4:
		status_lbl.text = "Room codes are 4 characters."
		return
	_show_waiting(true, "")
	net.join_game(code)

func _show_waiting(on: bool, code: String) -> void:
	choices.visible = not on
	waiting.visible = on
	code_lbl.get_parent().get_parent().visible = code != ""
	code_lbl.text = code

func _on_room_ready(code: String) -> void:
	_show_waiting(true, code)

func _on_status(text: String, _connected: bool) -> void:
	status_lbl.text = text
	# An error before the game started: go back to the choices.
	if not Online.in_room() and not text.begins_with("Looking") and not text.ends_with("..."):
		_show_waiting(false, "")

func _on_match_ready() -> void:
	get_tree().change_scene_to_file(net.TABLE_SCENE)

func _cancel() -> void:
	net.cancel_or_leave()
	_show_waiting(false, "")
	status_lbl.text = ""

func _back() -> void:
	if net and (Online.in_room() or waiting.visible):
		net.cancel_or_leave()
	Hub.to_picker()
