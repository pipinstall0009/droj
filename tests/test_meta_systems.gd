extends Node
## ============================================================================
## META SYSTEMS TEST — сохранения, настройки, передача загрузки (GameFlow).
## Проверяется только логика автолоадов: сцены меню собираются кодом и
## проверяются отдельным boot-прогоном.
## Запуск: godot --headless --path . res://scenes/tests/test_meta_systems.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

func _ready() -> void:
	var failures: int = 0
	failures += _test_save_roundtrip()
	failures += _test_slot_list()
	failures += _test_keybinding()
	failures += _test_volumes()
	failures += _test_pending_load()
	failures += _test_quality_presets()

	if failures == 0:
		print("[meta-test] PASS: save roundtrip, slot list, keybind, volume, pending load")
		get_tree().quit(0)
	else:
		printerr("[meta-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


## Сохранение → загрузка: все поля восстанавливаются.
func _test_save_roundtrip() -> int:
	var data := {
		"world_seed": 1234,
		"scene_path": "res://scenes/world.tscn",
		"playtime": 61.5,
		"player_hp": 87.0,
		"player_pos": Vector3(3.5, 1.2, -7.25),
		"coins": 40,
	}
	if not SaveManager.save_slot(2, data):
		printerr("[meta-test] FAIL: save_slot(2) вернул false")
		return 1
	var loaded := SaveManager.load_slot(2)
	var ok: bool = not loaded.is_empty() \
		and int(loaded["world_seed"]) == 1234 \
		and is_equal_approx(float(loaded["player_hp"]), 87.0) \
		and (loaded["player_pos"] as Vector3).is_equal_approx(Vector3(3.5, 1.2, -7.25)) \
		and int(loaded["coins"]) == 40
	SaveManager.delete_slot(2)
	if ok:
		return 0
	printerr("[meta-test] FAIL: roundtrip не совпал: %s" % str(loaded))
	return 1


## Список слотов: после удаления слот помечен пустым.
func _test_slot_list() -> int:
	var slots := SaveManager.get_slot_list()
	if slots.size() != SaveManager.MAX_SLOTS:
		printerr("[meta-test] FAIL: в списке %d слотов" % slots.size())
		return 1
	if slots[2]["exists"]:
		printerr("[meta-test] FAIL: слот 2 не удалён")
		return 1
	return 0


## Перебинд клавиши: InputMap получает физический код, дефолт восстанавливается.
func _test_keybinding() -> int:
	SettingsManager.set_keybinding("move_up", KEY_Z)
	var found := false
	for event in InputMap.action_get_events("move_up"):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_Z:
			found = true
	SettingsManager.set_keybinding("move_up", KEY_W)
	if not found:
		printerr("[meta-test] FAIL: перебинд move_up на Z не применился")
		return 1
	return 0


## Громкость: проценты конвертируются в dB на шине Master.
func _test_volumes() -> int:
	SettingsManager.set_volume("Master", 50.0)
	var idx := AudioServer.get_bus_index("Master")
	var expected: float = linear_to_db(0.5)
	var actual: float = AudioServer.get_bus_volume_db(idx)
	SettingsManager.set_volume("Master", 80.0)
	if idx < 0 or absf(actual - expected) > 0.1:
		printerr("[meta-test] FAIL: громкость 50%% дала %.2f dB, ожидалось %.2f" % [actual, expected])
		return 1
	return 0


## Пресеты качества: таблица + применение MSAA к корневому вьюпорту.
func _test_quality_presets() -> int:
	var failures: int = 0
	SettingsManager.set_quality("low")
	var low: Dictionary = SettingsManager.get_quality_profile()
	if not is_equal_approx(float(low["view_distance"]), 112.0):
		printerr("[meta-test] FAIL: low-view_distance = %s" % str(low["view_distance"]))
		failures += 1
	var vp := get_viewport()
	if vp == null or vp.msaa_3d != Viewport.MSAA_2X:
		printerr("[meta-test] FAIL: low-пресет не выставил MSAA 2x")
		failures += 1
	SettingsManager.set_quality("medium")
	var medium: Dictionary = SettingsManager.get_quality_profile()
	if not is_equal_approx(float(medium["view_distance"]), 168.0):
		printerr("[meta-test] FAIL: medium-view_distance = %s" % str(medium["view_distance"]))
		failures += 1
	if vp != null and vp.msaa_3d != Viewport.MSAA_4X:
		printerr("[meta-test] FAIL: medium-пресет не выставил MSAA 4x")
		failures += 1
	return failures


## Рука передачи загрузки: забрали — и буфер опустел.
func _test_pending_load() -> int:
	GameFlow.pending_load = { "world_seed": 555 }
	var taken: Dictionary = GameFlow.take_pending_load()
	if int(taken.get("world_seed", 0)) != 555 or not GameFlow.pending_load.is_empty():
		printerr("[meta-test] FAIL: pending_load не передаётся корректно")
		return 1
	return 0
