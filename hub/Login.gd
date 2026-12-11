extends Control
## Sign in, create an account, or continue as someone already saved on this phone.

var box: VBoxContainer
var saved_box: VBoxContainer
var email: LineEdit
var password: LineEdit
var player_name: LineEdit
var go_btn: Button
var mode_btn: Button
var status_lbl: Label
var server_edit: LineEdit
var creating := false
var busy := false

func _ready() -> void:
	HubUI.background(self)
	box = HubUI.column(self)
	box.add_child(HubUI.title("Game Hub"))
	var sub := HubUI.status("Play your games with friends anywhere")
	box.add_child(sub)

	saved_box = VBoxContainer.new()
	saved_box.add_theme_constant_override("separation", 14)
	box.add_child(saved_box)

	var form := HubUI.card()
	var f := VBoxContainer.new()
	f.add_theme_constant_override("separation", 18)
	form.add_child(f)
	box.add_child(form)

	f.add_child(HubUI.label("Sign in", 34))
	email = HubUI.input("Email")
	email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	player_name = HubUI.input("Player name (shown to others)")
	password = HubUI.input("Password", true)
	password.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	f.add_child(email)
	f.add_child(player_name)
	f.add_child(password)
	go_btn = HubUI.button("Sign in", true)
	f.add_child(go_btn)
	mode_btn = HubUI.button("New here? Create an account", false, 84)
	f.add_child(mode_btn)

	status_lbl = HubUI.status()
	box.add_child(status_lbl)

	var server_row := HBoxContainer.new()
	server_row.add_theme_constant_override("separation", 12)
	var sl := HubUI.label("Server", 26, HubUI.MUTED)
	server_edit = HubUI.input("Server address")
	server_edit.text = Online.server_host
	server_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	server_edit.custom_minimum_size.y = 76
	server_row.add_child(sl)
	server_row.add_child(server_edit)
	box.add_child(server_row)

	go_btn.pressed.connect(_on_go)
	mode_btn.pressed.connect(func(): _set_mode(not creating))
	password.text_submitted.connect(func(_t): _on_go())
	server_edit.text_changed.connect(func(t): Online.set_server_host(t))
	_set_mode(false)
	_refresh_saved()

func _set_mode(create: bool) -> void:
	creating = create
	player_name.visible = create
	go_btn.text = "Create account" if create else "Sign in"
	mode_btn.text = "Have an account? Sign in" if create else "New here? Create an account"
	status_lbl.text = "Passwords need at least 8 characters." if create else ""

func _refresh_saved() -> void:
	for c in saved_box.get_children():
		c.queue_free()
	var accounts := Online.saved_accounts()
	if accounts.is_empty():
		return
	saved_box.add_child(HubUI.label("Players on this phone", 28, HubUI.MUTED))
	for a in accounts:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var b := HubUI.button("Continue as %s" % a.username, true, 96)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_continue_as.bind(a))
		var x := HubUI.button("Remove", false, 96)
		x.custom_minimum_size.x = 150
		x.pressed.connect(func():
			Online.forget_account(a.user_id)
			_refresh_saved())
		row.add_child(b)
		row.add_child(x)
		saved_box.add_child(row)

func _continue_as(a: Dictionary) -> void:
	if busy:
		return
	_busy(true, "Signing in as %s..." % a.username)
	var err: String = await Online.sign_in_saved(a.user_id)
	_busy(false)
	if err == "":
		Hub.to_picker()
	elif err == "PASSWORD":
		_set_mode(false)
		email.text = a.email
		password.grab_focus()
		status_lbl.text = "Please enter the password for %s." % a.username
	else:
		status_lbl.text = err

func _on_go() -> void:
	if busy:
		return
	if email.text.strip_edges() == "" or password.text == "":
		status_lbl.text = "Enter your email and password."
		return
	_busy(true, "Creating your account..." if creating else "Signing in...")
	var err: String
	if creating:
		err = await Online.register(email.text, password.text, player_name.text)
	else:
		err = await Online.sign_in(email.text, password.text)
	_busy(false)
	if err == "":
		password.text = ""
		Hub.to_picker()
	else:
		status_lbl.text = err

func _busy(on: bool, msg: String = "") -> void:
	busy = on
	go_btn.disabled = on
	mode_btn.disabled = on
	if msg != "":
		status_lbl.text = msg
