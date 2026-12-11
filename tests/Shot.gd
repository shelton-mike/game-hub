extends Node
## Renders each hub screen to /tmp/shot_<name>.png (visual check).
func _ready() -> void:
	await Online.register("shot%d@test.local" % (randi() % 99999), "pw-12345678", "Mike")
	for s in ["Login", "GamePicker", "Room"]:
		if s == "Room":
			Hub.current_game = Games.find("pigs")
		var n: Node = load("res://hub/%s.tscn" % s).instantiate()
		add_child(n)
		for i in 8: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/shot_%s.png" % s)
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()
