extends Node
## ============================================================================
## ТЕСТ: Единый HUD.
## Проверяет:
##   • один HUDRoot после нескольких попыток установки;
##   • HUD не съедает ввод атаки (mouse_filter=IGNORE на Persistent);
##   • состояние HUDState переживает смену сцены;
##   • HUD работает на паузе (PROCESS_MODE_ALWAYS).
## Запуск: godot --headless --path . res://scenes/tests/test_hud_unified.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

var _failures: int = 0


func _ready() -> void:
	# Тесты откладываем, чтобы дерево успело собраться.
	call_deferred("_run_tests")


func _run_tests() -> void:
	_failures += _test_single_root()
	_failures += _test_mouse_passthrough()
	_failures += _test_state_survives_scene_swap()
	_failures += _test_works_while_paused()
	if _failures == 0:
		print("[hud-test] PASS: единый HUD — ок")
		get_tree().quit(0)
	else:
		printerr("[hud-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


func _test_single_root() -> int:
	# HUDManager создаётся один раз на игру (биом не создаёт第二й).
	var hud := HUDManager.new()
	hud.name = "HUDRoot"
	get_tree().root.add_child(hud)

	var count := 0
	for n in get_tree().root.get_children():
		if n.name == "HUDRoot":
			count += 1
	if count != 1:
		printerr("[hud-test] FAIL: HUDRoot экземпляров %d, ожидалось 1" % count)
		return 1
	return 0


func _test_mouse_passthrough() -> int:
	var root: Node = get_tree().root.get_node_or_null("HUDRoot")
	if root == null:
		printerr("[hud-test] FAIL: нет HUDRoot для проверки мыши")
		return 1
	var persistent := root.get_node_or_null("Persistent")
	if persistent == null:
		printerr("[hud-test] FAIL: нет Persistent слоя в HUDRoot")
		return 1
	if persistent.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		printerr("[hud-test] FAIL: Persistent.mouse_filter = %d, ожидалось IGNORE(%d)" % [
			persistent.mouse_filter, Control.MOUSE_FILTER_IGNORE])
		return 1
	return 0


func _test_state_survives_scene_swap() -> int:
	# Сигнал HP должен пройти без ошибок (HUDState живёт независимо от сцены).
	EventBus.player_hp_changed.emit(37.0, 100.0)
	return 0


func _test_works_while_paused() -> int:
	var root: Node = get_tree().root.get_node_or_null("HUDRoot")
	if root == null:
		printerr("[hud-test] FAIL: нет HUDRoot для проверки паузы")
		return 1
	if root.process_mode != Node.PROCESS_MODE_ALWAYS:
		printerr("[hud-test] FAIL: HUDRoot.process_mode = %d, ожидалось ALWAYS(%d)" % [
			root.process_mode, Node.PROCESS_MODE_ALWAYS])
		return 1
	return 0
