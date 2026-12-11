extends Control
## Choose a game. Every game in Games.LIST gets a card.

func _ready() -> void:
	HubUI.background(self)
	var box := HubUI.column(self, 26)

	var top := HBoxContainer.new()
	var hi := HubUI.label("Hi, %s" % Online.username(), 34)
	hi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sw := HubUI.button("Switch player", false, 80)
	sw.custom_minimum_size.x = 250
	sw.pressed.connect(_switch)
	top.add_child(hi)
	top.add_child(sw)
	box.add_child(top)
	box.add_child(HubUI.label("Pick a game", 52))

	for g in Games.LIST:
		var c := HubUI.card()
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 12)
		c.add_child(v)
		var stripe := ColorRect.new()
		stripe.color = g.color
		stripe.custom_minimum_size = Vector2(0, 10)
		v.add_child(stripe)
		v.add_child(HubUI.label(g.name, 40))
		v.add_child(HubUI.label("%s · %s" % [g.players, g.blurb], 27, HubUI.MUTED))
		var b := HubUI.button("Play" if g.ready else "Coming soon", g.ready, 92)
		b.disabled = not g.ready
		b.pressed.connect(Hub.open_game.bind(g.id))
		v.add_child(b)
		box.add_child(c)

func _switch() -> void:
	await Online.sign_out()
	Hub.to_login()
