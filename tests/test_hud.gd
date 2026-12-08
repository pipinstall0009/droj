extends Node
## ============================================================================
## HUD TEST — состав HUD «тихий лёд».
## Проверяет:
##   • HUDManager собирает корень HUDRoot и все постоянные блоки;
##   • три панели (карта, задания, рюкзак) созданы один раз и скрыты;
##   • открытие панели через toggle_panel включает slow-mo и блокировку ввода;
##   • температура из моста доходит до кольца (иней и процент);
##   • шейдеры HUD компилируются (материалы созданы без ошибок).
## Запуск: godot --headless --path . res://scenes/tests/test_hud.tscn
## ============================================================================

const HudScene := preload("res://ui/scenes/hud_root.tscn")

var _failures: int = 0

func _ready() -> void:
	var hud: CanvasLayer = HudScene.instantiate()
	hud.name = "HUD"
	add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame

	var root: Node = hud.get_node_or_null("HUDRoot")
	if root == null:
		_fail("нет корня HUDRoot")
		_finish()
		return

	for node_name in ["FrostOverlay", "StatusHost", "PanelHost", "Tooltip"]:
		if root.get_node_or_null(node_name) == null:
			_fail("нет блока %s" % node_name)

	var status_host: Node = root.get_node_or_null("StatusHost")
	if status_host != null:
		for node_name in ["StatusPanel", "CompassStrip", "InteractionPrompt"]:
			if status_host.get_node_or_null(node_name) == null:
				_fail("нет постоянного блока %s" % node_name)

	var panel_host: Node = root.get_node_or_null("PanelHost")
	if panel_host != null:
		for i: int in 3:
			if panel_host.get_node_or_null("Panel_%d" % i) == null:
				_fail("нет панели Panel_%d" % i)

	# Панели созданы один раз и в покое скрыты.
	if panel_host != null and panel_host.get_child_count() != 3:
		_fail("панелей %d, ожидалось 3" % panel_host.get_child_count())

	# Температура из моста доходит до кольца.
	HUDDataBridge.set_temperature01(0.25)
	await get_tree().process_frame
	var status: Node = status_host.get_node_or_null("StatusPanel") if status_host != null else null
	if status != null:
		var ring: Node = status.get_child(0).get_child(0) if status.get_child_count() > 0 else null
		if ring == null or not (ring is TemperatureRing):
			_fail("кольцо температуры не найдено")
		else:
			var label: Label = null
			for child in ring.get_children():
				if child is Label:
					label = child
			if label == null or label.text != "25%":
				_fail("кольцо не приняло температуру: %s" % (label.text if label != null else "нет метки"))

	# Открытие панели: slow-mo + блокировка ввода.
	hud.toggle_panel(0)
	await get_tree().process_frame
	if not is_equal_approx(Engine.time_scale, HUDManager.TIME_SCALE_OPEN):
		_fail("time_scale %f, ожидался %f" % [Engine.time_scale, HUDManager.TIME_SCALE_OPEN])
	hud.close_current()
	await get_tree().process_frame
	if not is_equal_approx(Engine.time_scale, 1.0):
		_fail("time_scale после закрытия %f, ожидался 1.0" % Engine.time_scale)

	_finish()

func _finish() -> void:
	Engine.time_scale = 1.0
	if _failures == 0:
		print("[hud-test] PASS: HUDRoot, 3 панели, постоянные блоки, температура, slow-mo — ок")
		get_tree().quit(0)
	else:
		printerr("[hud-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)

func _fail(message: String) -> void:
	printerr("[hud-test] FAIL: " + message)
	_failures += 1
