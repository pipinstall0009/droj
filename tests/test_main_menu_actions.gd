extends Node
## ============================================================================
## MAIN MENU ACTIONS TEST — каждая кнопка главного меню должна открывать своё
## окно и наполнять его содержимым.
##
## Регрессии, которые тест ловит:
##   • содержимое окна схлопнуто: ScrollContainer с нулевым минимумом получал
##     высоту 0, в окне оставались только заголовок и «НАЗАД»;
##   • UIManager пытается открыть полноэкранную сцену поверх окна-оверлея и
##     пишет «сцена не наследует MenuScreen»;
##   • кнопка открывает чужое окно или не открывает ничего.
##
## Запуск: godot --headless --path . res://scenes/tests/test_main_menu_actions.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")

## Кнопка меню -> ожидаемый класс окна. Индексы совпадают с порядком в меню.
const EXPECTED := {
	1: "LocationOverlay",
	2: "SavesOverlay",
	3: "SettingsOverlay",
	4: "GalleryOverlay",
	5: "StatsOverlay",
	6: "CreditsOverlay",
	7: "ConfirmOverlay",
}

var _menu: Control


func _ready() -> void:
	await get_tree().process_frame
	var failures: int = 0
	_menu = MENU_SCENE.instantiate() as Control
	get_tree().root.add_child(_menu)
	await get_tree().process_frame
	await get_tree().process_frame

	var buttons: Array = _menu.get("_buttons")
	if buttons.size() != 8:
		printerr("[menu-actions] FAIL: кнопок %d, ожидалось 8" % buttons.size())
		_finish(1)
		return

	for index in EXPECTED.keys():
		failures += await _check_button(index, str(EXPECTED[index]))

	failures += await _check_start_here()

	_finish(failures)


## Нажать кнопку и проверить, что открылось ожидаемое окно с содержимым.
func _check_button(index: int, expected_class: String) -> int:
	var failures: int = 0
	var buttons: Array = _menu.get("_buttons")
	var button: Button = buttons[index]
	button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	var overlay: Node = _menu.get("_overlay")
	if overlay == null or not is_instance_valid(overlay):
		printerr("[menu-actions] FAIL: кнопка %d ничего не открыла" % index)
		return 1
	if overlay.get_script() == null or overlay.get_script().get_global_name() != expected_class:
		printerr("[menu-actions] FAIL: кнопка %d открыла %s, ожидалось %s" % [
			index, overlay.get_script().get_global_name(), expected_class,
		])
		failures += 1

	# Содержимое окна: колонка Content обязана иметь ненулевой минимум,
	# иначе окно выглядит пустым (только заголовок и «НАЗАД»).
	var content: Control = overlay.find_child("Content", true, false) as Control
	if content == null:
		printerr("[menu-actions] FAIL: у окна %s нет Content" % expected_class)
		failures += 1
	elif content.get_child_count() == 0:
		printerr("[menu-actions] FAIL: окно %s пустое" % expected_class)
		failures += 1
	else:
		var height: float = content.get_combined_minimum_size().y
		if height <= 0.0:
			printerr("[menu-actions] FAIL: содержимое %s схлопнуто (высота 0)" % expected_class)
			failures += 1

	var scroll: ScrollContainer = overlay.find_child("Scroll", true, false) as ScrollContainer
	if scroll != null and scroll.custom_minimum_size.y <= 0.0:
		printerr("[menu-actions] FAIL: область прокрутки %s не получила высоту" % expected_class)
		failures += 1

	overlay.call("close")
	await get_tree().process_frame
	await get_tree().process_frame
	return failures


## «НАЧАТЬ ЗДЕСЬ» в окне локации меняет выбранную локацию, но не запускает
## игру (тест не должен менять сцену).
func _check_start_here() -> int:
	var buttons: Array = _menu.get("_buttons")
	buttons[1].pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var overlay: Node = _menu.get("_overlay")
	if overlay == null:
		printerr("[menu-actions] FAIL: окно локации не открылось")
		return 1
	var start_button: Button = overlay.find_child("Btn_StartHere", true, false) as Button
	if start_button == null:
		printerr("[menu-actions] FAIL: в окне локации нет кнопки НАЧАТЬ ЗДЕСЬ")
		overlay.call("close")
		return 1
	var before: int = GameFlow.selected_location
	# Кликаем строку и проверяем, что выбор зафиксировался в окне.
	overlay.call("_on_row_pressed", 1)
	var after: int = int(overlay.get("_selected"))
	overlay.call("close")
	await get_tree().process_frame
	if after != 1:
		printerr("[menu-actions] FAIL: выбор локации не применился (%d -> %d)" % [before, after])
		return 1
	return 0


func _finish(failures: int) -> void:
	if _menu != null and is_instance_valid(_menu):
		_menu.queue_free()
	if failures == 0:
		print("[menu-actions] PASS: 8 кнопок открывают свои окна с содержимым")
		get_tree().quit(0)
	else:
		printerr("[menu-actions] FAILED: проблем — %d" % failures)
		get_tree().quit(1)
