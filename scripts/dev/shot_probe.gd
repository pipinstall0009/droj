extends Node
## ============================================================================
## SHOT PROBE — снимок кадра оконного прогона для визуальной проверки света.
## В headless картинки нет, поэтому запускать БЕЗ --headless.
##
##   godot --path . res://scenes/dev/shot_probe.tscn -- --target=winter --out=res://.tmp/shot_winter.png
##   godot --path . res://scenes/dev/shot_probe.tscn -- --target=village --out=res://.tmp/shot_village.png
##
## Опции: --target=winter|village, --out=путь.png, --settle=секунды, --yaw=градусы
## (поворот игрока перед снимком — чтобы посмотреть разные зоны).
## ============================================================================

func _ready() -> void:
	var target: String = "winter"
	var out_path: String = "res://.tmp/shot.png"
	var settle: float = 3.0
	var yaw: float = 0.0
	var sweep: bool = false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--target="):
			target = arg.trim_prefix("--target=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
		elif arg.begins_with("--settle="):
			settle = float(arg.trim_prefix("--settle="))
		elif arg.begins_with("--yaw="):
			yaw = float(arg.trim_prefix("--yaw="))
		elif arg == "--sweep-light":
			sweep = true

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	var packed: PackedScene = preload("res://scenes/winter_biome.tscn") if target == "winter" \
		else preload("res://scenes/world.tscn")
	add_child(packed.instantiate())
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	await get_tree().create_timer(settle).timeout

	if sweep:
		_sweep_light(out_path, "res://.tmp")
		return

	if not is_zero_approx(yaw):
		for node in get_tree().get_nodes_in_group("player"):
			if node is Node3D:
				(node as Node3D).rotation.y = deg_to_rad(yaw)
		await get_tree().create_timer(0.6).timeout

	var img: Image = get_viewport().get_texture().get_image()
	var error: int = img.save_png(out_path)
	print("[shot] %s → %s (%dx%d) err=%d" % [target, out_path, img.get_width(), img.get_height(), error])
	get_tree().quit(0)


## Диагностика света: серия вариантов окружения в одном прогоне.
## Пишет .tmp/light_N_<вариант>.png — сравнивать глазами.
func _sweep_light(base_path: String, dir_path: String) -> void:
	var scene: Node = get_tree().current_scene
	var moon := scene.find_child("Moon", true, false) as DirectionalLight3D
	var env_node := scene.find_child("WinterEnvironment", true, false) as WorldEnvironment
	var terrain := scene.find_child("SnowTerrain", true, false) as MeshInstance3D
	if moon == null or env_node == null:
		print("[shot] sweep: нет Moon/WinterEnvironment")
		get_tree().quit(1)
		return
	var env: Environment = env_node.environment

	var variants: Array = [
		["base", Callable()],
		["no_moon_shadow", func() -> void: moon.shadow_enabled = false],
		["moon_energy_1", func() -> void:
			moon.shadow_enabled = true
			moon.light_energy = 1.0],
		["ambient_sky_2", func() -> void:
			moon.light_energy = 0.32
			env.ambient_light_energy = 2.0],
		["terrain_no_cast", func() -> void:
			env.ambient_light_energy = 0.45
			if terrain != null:
				terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF],
	]

	for i in variants.size():
		var variant: Array = variants[i]
		var apply: Callable = variant[1]
		if apply.is_valid():
			apply.call()
		await get_tree().create_timer(0.5).timeout
		var img: Image = get_viewport().get_texture().get_image()
		var path: String = "%s/light_%d_%s.png" % [dir_path, i, variant[0]]
		img.save_png(path)
		print("[shot] sweep %s → %s" % [variant[0], path])
	get_tree().quit(0)
