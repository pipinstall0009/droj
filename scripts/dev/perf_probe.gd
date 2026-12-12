extends Node
## ============================================================================
## PERF PROBE — замер baseline DC/FPS на текущем билде (оконный прогон!).
## В headless рендер-мониторы всегда 0, поэтому запускать БЕЗ --headless.
##
##   godot --path . res://scenes/dev/perf_probe.tscn -- --target=village
##   godot --path . res://scenes/dev/perf_probe.tscn -- --target=winter
##
## Печатает строки [PERF]:
##   <target>/idle — стоя на месте (после прогрева чанков);
##   <target>/run  — в движении (клавиша вперёд зажата).
## VSync принудительно выключен: нужен потолок FPS движка, а не 60 Гц монитора.
## ============================================================================

const SETTLE_SECONDS: float = 4.0       # прогрев чанков/шейдеров
const SAMPLES: int = 6
const SAMPLE_GAP: float = 0.5
const RUN_SECONDS: float = 1.5          # разбег перед замером «на бегу»


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	var target: String = "village"
	var quality: String = ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--target="):
			target = arg.trim_prefix("--target=")
		elif arg.begins_with("--quality="):
			quality = arg.trim_prefix("--quality=")

	# Пресет выставляем ДО создания сцены: она читает его при загрузке.
	# Меняем только поле в памяти (без записи в настройки пользователя).
	if quality != "" and SettingsManager.QUALITY_PRESETS.has(quality):
		SettingsManager.set_quality(quality)

	var packed: PackedScene = preload("res://scenes/winter_biome.tscn") if target == "winter" \
		else preload("res://scenes/world.tscn")
	add_child(packed.instantiate())
	# Игрок при спавне захватывает мышь — возвращаем курсор пользователю.
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var viewport := get_viewport()
	print("[PERF] target=%s quality=%s renderer=%s vsync=off window=%dx%d" % [
		target,
		SettingsManager.get_quality(),
		str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		viewport.get_visible_rect().size.x,
		viewport.get_visible_rect().size.y,
	])

	await _measure("%s/idle" % target, SETTLE_SECONDS)
	Input.action_press("move_up")
	await _measure("%s/run" % target, RUN_SECONDS)
	Input.action_release("move_up")

	get_tree().quit(0)


func _measure(label: String, settle: float) -> void:
	await get_tree().create_timer(settle).timeout
	var fps_sum: float = 0.0
	var dc_sum: float = 0.0
	var prim_sum: float = 0.0
	var objs_sum: float = 0.0
	for i in SAMPLES:
		fps_sum += Engine.get_frames_per_second()
		dc_sum += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prim_sum += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		objs_sum += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		await get_tree().create_timer(SAMPLE_GAP).timeout
	var n: float = float(SAMPLES)
	print("[PERF] %-14s FPS=%.0f DC=%.0f PRIM=%.0f OBJ=%.0f" % [
		label, fps_sum / n, dc_sum / n, prim_sum / n, objs_sum / n])
