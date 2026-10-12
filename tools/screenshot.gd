extends SceneTree

func _init() -> void:
	call_deferred(&"_run")

func _run() -> void:
	var packed := load("res://scenes/world.tscn") as PackedScene
	if packed == null:
		print("FAILED load world")
		quit(1)
		return
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	root.current_scene = scene
	# Ждём несколько кадров для стабилизации камеры и рендера.
	for i in 30:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("res://tools/player_screenshot.png")
	print("SCREENSHOT SAVED ", img.get_width(), "x", img.get_height())
	quit(0)