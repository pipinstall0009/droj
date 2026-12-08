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
	var pos_xz: Vector2 = Vector2.INF
	var sweep: bool = false
	var scene_path: String = ""
	var menu_press: int = -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--target="):
			target = arg.trim_prefix("--target=")
		elif arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
		elif arg.begins_with("--settle="):
			settle = float(arg.trim_prefix("--settle="))
		elif arg.begins_with("--yaw="):
			yaw = float(arg.trim_prefix("--yaw="))
		elif arg.begins_with("--scene="):
			scene_path = arg.trim_prefix("--scene=")
		elif arg.begins_with("--menu="):
			# Нажать кнопку главного меню по индексу (0..7) перед снимком.
			menu_press = int(arg.trim_prefix("--menu="))
		elif arg == "--sweep-light":
			sweep = true
		elif arg.begins_with("--pos="):
			var parts: PackedStringArray = arg.trim_prefix("--pos=").split(",")
			if parts.size() == 2:
				pos_xz = Vector2(float(parts[0]), float(parts[1]))

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	var packed: PackedScene = preload("res://scenes/winter_biome.tscn") if target == "winter" \
		else preload("res://scenes/world.tscn")
	if scene_path != "":
		packed = load(scene_path) as PackedScene
	add_child(packed.instantiate())
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	await get_tree().create_timer(settle).timeout

	if menu_press >= 0:
		# Снимок окна главного меню: нажимаем кнопку и ждём анимацию окна.
		var menu_button := find_child("Menu_%d" % menu_press, true, false) as Button
		if menu_button == null:
			print("[shot] menu: кнопка Menu_%d не найдена" % menu_press)
		else:
			menu_button.pressed.emit()
			await get_tree().create_timer(0.5).timeout

	if sweep:
		_sweep_light(out_path, "res://.tmp")
		return

	# Телепорт в зону: сначала даём сцене достроить стартовые чанки, потом
	# переносим игрока и ждём, пока стример подгрузит новые (бюджет 3 мс/кадр).
	if pos_xz != Vector2.INF:
		await get_tree().create_timer(1.0).timeout
		_teleport_player(pos_xz, yaw)
		await get_tree().create_timer(3.0).timeout

	if not is_zero_approx(yaw):
		for node in get_tree().get_nodes_in_group("player"):
			if node is Node3D:
				(node as Node3D).rotation.y = deg_to_rad(yaw)
		await get_tree().create_timer(0.6).timeout

	var img: Image = get_viewport().get_texture().get_image()
	var error: int = img.save_png(out_path)
	print("[shot] %s → %s (%dx%d) err=%d" % [target, out_path, img.get_width(), img.get_height(), error])
	get_tree().quit(0)


## Поставить игрока в точку мира (x, z) на высоту рельефа и повернуть.
func _teleport_player(pos_xz: Vector2, yaw_degrees: float) -> void:
	var scene: Node = get_tree().current_scene
	var terrain: Node = scene.find_child("Terrain", true, false)
	var player: Node3D = null
	for node in get_tree().get_nodes_in_group("player"):
		if node is Node3D:
			player = node
			break
	if player == null or terrain == null:
		print("[shot] teleport: нет игрока или рельефа")
		return
	var height: float = float(terrain.call("height_at", pos_xz.x, pos_xz.y))
	player.position = Vector3(pos_xz.x, height + 0.8, pos_xz.y)
	player.rotation.y = deg_to_rad(yaw_degrees)
	print("[shot] teleport → %s (y=%.1f), yaw=%.0f" % [str(pos_xz), height, yaw_degrees])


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
