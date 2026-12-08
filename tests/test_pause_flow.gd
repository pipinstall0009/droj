extends Node
## ============================================================================
## PAUSE FLOW TEST — экраны UIManager в игре (не в главном меню).
##
## Регрессии, которые тест ловит:
##   • блокировщик ввода лежал ПОВЕРХ экранов и съедал клики по кнопкам паузы;
##   • UIManager открывал полноэкранную сцену настроек поверх паузы;
##   • сигналы navigate_next / back_requested не были подключены — кнопки
##     «Настройки» и «Назад» в паузе не делали ничего;
##   • после закрытия паузы дерево оставалось на паузе.
##
## Запуск: godot --headless --path . res://scenes/tests/test_pause_flow.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

var _failures: int = 0


func _ready() -> void:
	# Мир не нужен: проверяем только UI-слой менеджера.
	await get_tree().process_frame
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)

	_check_layers()
	await _check_pause_open()
	await _check_pause_settings()
	await _check_pause_close()

	if _failures == 0:
		print("[pause-flow] PASS: пауза, настройки поверх паузы и возврат работают")
		get_tree().quit(0)
	else:
		printerr("[pause-flow] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


## Порядок слоёв: блокировщик ввода должен быть НИЖЕ контейнера экранов.
func _check_layers() -> void:
	var blocker: Node = UIManager.get_node_or_null("InputBlocker")
	var screens: Node = UIManager.get_node_or_null("ScreenContainer")
	var overlays: Node = UIManager.get_node_or_null("OverlayLayer")
	if blocker == null or screens == null or overlays == null:
		printerr("[pause-flow] FAIL: у UIManager нет InputBlocker/ScreenContainer/OverlayLayer")
		_failures += 1
		return
	var blocker_index: int = blocker.get_index()
	if blocker_index > screens.get_index() or blocker_index > overlays.get_index():
		printerr("[pause-flow] FAIL: InputBlocker выше экранов (съест клики)")
		_failures += 1


func _check_pause_open() -> void:
	UIManager.open_pause_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	if not get_tree().paused:
		printerr("[pause-flow] FAIL: дерево не встало на паузу")
		_failures += 1
	var screen: Node = UIManager.get_node_or_null("ScreenContainer/PauseMenu")
	if screen == null:
		printerr("[pause-flow] FAIL: экран паузы не открылся")
		_failures += 1
		return
	if not screen.visible:
		printerr("[pause-flow] FAIL: экран паузы невидим")
		_failures += 1
	var buttons: Array[Node] = screen.find_children("*", "Button", true, false)
	if buttons.size() < 4:
		printerr("[pause-flow] FAIL: в паузе %d кнопок, ожидалось 4" % buttons.size())
		_failures += 1


## «Настройки» в паузе открывают окно поверх экрана, а не меняют сцену.
func _check_pause_settings() -> void:
	var screen: Node = UIManager.get_node_or_null("ScreenContainer/PauseMenu")
	if screen == null:
		return
	var settings_button: Button = screen.find_child("Btn_settings", true, false) as Button
	if settings_button == null:
		printerr("[pause-flow] FAIL: в паузе нет кнопки настроек")
		_failures += 1
		return
	settings_button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var overlay: Node = UIManager.get_node_or_null("OverlayLayer/SettingsOverlay")
	if overlay == null:
		printerr("[pause-flow] FAIL: настройки из паузы не открылись")
		_failures += 1
		return
	var content: Control = overlay.find_child("Content", true, false) as Control
	if content == null or content.get_child_count() == 0:
		printerr("[pause-flow] FAIL: окно настроек в паузе пустое")
		_failures += 1
	overlay.call("close")
	# Закрытие анимировано (затухание 0.14 с), узел удаляется после твина.
	await get_tree().create_timer(0.3, true).timeout
	if UIManager.get_node_or_null("OverlayLayer/SettingsOverlay") != null:
		printerr("[pause-flow] FAIL: окно настроек не закрылось")
		_failures += 1


func _check_pause_close() -> void:
	UIManager.close_pause_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	if get_tree().paused:
		printerr("[pause-flow] FAIL: дерево осталось на паузе после закрытия паузы")
		_failures += 1
	if GameStateManager.state != GameStateManager.GameState.GAMEPLAY:
		printerr("[pause-flow] FAIL: состояние %s, ожидалось GAMEPLAY" % [
			GameStateManager.STATE_NAMES[GameStateManager.state]])
		_failures += 1
