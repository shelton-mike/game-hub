extends Node
## Renders each hub screen to shot_<name>.png in the user data folder (visual
## check). Run with a window; add -- --server=<address> to sign in elsewhere.
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--server="):
			Online.server_host = a.split("=")[1]
			Online._make_client()
	await Online.register("shot%d@test.local" % (randi() % 99999), "pw-12345678", "Mike%d" % (randi() % 999))
	for s in ["Login", "GamePicker", "Room"]:
		if s == "Room":
			Hub.current_game = Games.find("pigs")
		var n: Node = load("res://hub/%s.tscn" % s).instantiate()
		add_child(n)
		for i in 8: await get_tree().process_frame
		var path := OS.get_user_data_dir().path_join("shot_%s.png" % s)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()
