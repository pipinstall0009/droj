extends Node
## ============================================================================
## UI MENUS TEST — регрессия «съехавшего меню».
## Косяк: корневой Control меню-сцены оставался 0×0 (голый set_anchors_preset
## не растягивает корень под окном), вся верстка стягивалась в угол экрана.
## Тест инстанцирует каждую меню-сцену ПРЯМО в корневой Window — те же
## условия, что у настоящего main scene — и требует:
##   • корень растянут на экран (>= 1200×600);
##   • фон (ColorRect) покрывает экран;
##   • ожидаемые кнопки на месте.
## Запуск: godot --headless --path . res://scenes/tests/test_ui_menus.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const MENUS := {
	"res://scenes/ui/main_menu.tscn": { "min_buttons": 5 },
	"res://scenes/ui/save_load_menu.tscn": { "min_buttons": 6 },
	"res://scenes/ui/settings_menu.tscn": { "min_buttons": 6 },
}
const MIN_WIDTH: float = 1200.0
const MIN_HEIGHT: float = 600.0


func _ready() -> void:
	await get_tree().process_frame
	var failures: int = 0
	for path in MENUS.keys():
		failures += await _check_menu(path, int(MENUS[path]["min_buttons"]))
	if failures == 0:
		print("[ui-menus-test] PASS: 3 меню — корни растянуты, фоны и кнопки на месте")
		get_tree().quit(0)
	else:
		printerr("[ui-menus-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


func _check_menu(path: String, min_buttons: int) -> int:
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		printerr("[ui-menus-test] FAIL: не загрузилась сцена %s" % path)
		return 1
	var menu: Control = scene.instantiate() as Control
	# Прямо в корневой Window — воспроизводим условия настоящего main scene.
	get_tree().root.add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame

	var failures: int = 0
	if menu.size.x < MIN_WIDTH or menu.size.y < MIN_HEIGHT:
		printerr("[ui-menus-test] FAIL: %s корень %s — не растянут на экран" % [path, menu.size])
		failures += 1

	var rects := menu.find_children("*", "ColorRect", true, false)
	var bg_ok := false
	for rect in rects:
		if (rect as ColorRect).size.x >= MIN_WIDTH and (rect as ColorRect).size.y >= MIN_HEIGHT:
			bg_ok = true
	if not bg_ok:
		printerr("[ui-menus-test] FAIL: %s — фон не покрывает экран" % path)
		failures += 1

	var buttons := menu.find_children("*", "Button", true, false)
	if buttons.size() < min_buttons:
		printerr("[ui-menus-test] FAIL: %s — кнопок %d, ожидалось минимум %d" % [
			path, buttons.size(), min_buttons,
		])
		failures += 1

	menu.queue_free()
	await get_tree().process_frame
	return failures
