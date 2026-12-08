extends Node
## ============================================================================
## GAME LOOP TEST — смерть, сейвы, загрузка мира, переходы.
## Проверяет:
##   • экран смерти: GAME_OVER, пауза мира, панель показана, двойная смерть
##     невозможна (player_died срабатывает ровно один раз);
##   • миграцию сейва v1 → v2: world_state дополняется, версия обновляется;
##   • загрузку зимнего мира: сид/позиция/HP из pending_load применяются,
##     чанки прогреты ДО первого кадра (нет «падения в пустоту»);
##   • переходы туда-обратно без утечек узлов.
## Запуск: godot --headless --path . res://scenes/tests/test_game_loop.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const WORLD_SCENE := preload("res://scenes/world.tscn")
const WINTER_SCENE := preload("res://scenes/winter_biome.tscn")
const TEST_SLOT: int = 4
const SETTLE_SECONDS: float = 1.5
const FADE_SECONDS: float = 0.9

var _died_count: int = 0


func _ready() -> void:
	# Тесты сами задают предусловия: пресет качества — средний.
	SettingsManager.set_quality("medium")
	EventBus.player_died.connect(_on_player_died)
	var failures: int = 0
	failures += await _test_death_screen()
	failures += _test_save_migration()
	failures += _test_save_roundtrip()
	failures += _test_save_v4_migration()
	failures += _test_atomic_write()
	failures += await _test_pending_load_winter()
	failures += await _test_quality_low_winter()
	failures += await _test_transitions_no_leaks()
	SaveManager.delete_slot(TEST_SLOT)

	if failures == 0:
		print("[game-loop-test] PASS: смерть, миграция сейвов, загрузка мира и переходы — ок")
		get_tree().quit(0)
	else:
		printerr("[game-loop-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


func _on_player_died() -> void:
	_died_count += 1


func _test_death_screen() -> int:
	var failures: int = 0
	var world: Node = WORLD_SCENE.instantiate()
	world.set("world_seed", 4242)
	add_child(world)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		_fail("нет игрока в мире")
		return 1
	var player := players[0] as AdvancedPlayerController
	player.take_damage(99999.0)
	await get_tree().create_timer(FADE_SECONDS).timeout

	if GameStateManager.state != GameStateManager.GameState.GAME_OVER:
		_fail("состояние %d, ожидалось GAME_OVER" % int(GameStateManager.state))
		failures += 1
	if not get_tree().paused:
		_fail("мир не поставлен на паузу на экране смерти")
		failures += 1
	var ui := world.get_node_or_null("UI")
	if ui == null or not bool(ui.call("is_end_screen_shown")):
		_fail("экран смерти не показан")
		failures += 1
	if _died_count != 1:
		_fail("player_died сработал %d раз, ожидался 1" % _died_count)
		failures += 1

	# Вторая смерть недопустима: урон по мёртвому игроку игнорируется.
	player.take_damage(99999.0)
	await get_tree().process_frame
	if _died_count != 1:
		_fail("двойная смерть: player_died сработал повторно")
		failures += 1

	get_tree().paused = false
	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return failures


## Сейв v1 (без world_state) обязан мигрировать в v2 на загрузке.
func _test_save_migration() -> int:
	var v1 := {
		"version": 1,
		"world_seed": 321,
		"scene_path": "res://scenes/world.tscn",
		"playtime": 10.0,
		"player_hp": 50.0,
		"player_pos": [1.0, 2.0, 3.0],
		"coins": 5,
		"timestamp_unix": 111.0,
	}
	var file := FileAccess.open(SaveManager.slot_path(TEST_SLOT), FileAccess.WRITE)
	file.store_string(JSON.stringify(v1))
	file.close()
	var loaded := SaveManager.load_slot(TEST_SLOT)
	var ok: bool = int(loaded.get("version", 0)) == SaveManager.SAVE_VERSION \
		and loaded.get("world_state", null) is Dictionary \
		and int(loaded.get("world_seed", 0)) == 321
	SaveManager.delete_slot(TEST_SLOT)
	if ok:
		return 0
	_fail("миграция v1 → v2 не сработала: %s" % str(loaded))
	return 1


## Полный круг: сохранили → прочитали → все поля на месте.
func _test_save_roundtrip() -> int:
	var data := {
		"world_seed": 12345,
		"scene_path": "res://scenes/winter_biome.tscn",
		"playtime": 123.5,
		"player_hp": 77.0,
		"player_pos": Vector3(4.0, 5.0, 6.0),
		"coins": 42,
		"cleared_targets": 7,
		"total_targets": 12,
		"world_state": {"note": "test"},
	}
	if not SaveManager.save_slot(TEST_SLOT, data):
		_fail("roundtrip: save_slot вернул false")
		return 1
	var loaded := SaveManager.load_slot(TEST_SLOT)
	var pos: Vector3 = loaded.get("player_pos", Vector3.ZERO)
	var ok: bool = int(loaded.get("world_seed", 0)) == 12345 \
		and is_equal_approx(float(loaded.get("playtime", 0.0)), 123.5) \
		and is_equal_approx(float(loaded.get("player_hp", 0.0)), 77.0) \
		and pos.is_equal_approx(Vector3(4.0, 5.0, 6.0)) \
		and int(loaded.get("coins", 0)) == 42 \
		and int(loaded.get("cleared_targets", 0)) == 7 \
		and int(loaded.get("total_targets", 0)) == 12 \
		and int(loaded.get("version", 0)) == SaveManager.SAVE_VERSION
	SaveManager.delete_slot(TEST_SLOT)
	if ok:
		return 0
	_fail("roundtrip: поля не совпали: %s" % str(loaded))
	return 1


## Сейв версии 4 (другая ветка) обязан читаться, а не считаться повреждённым.
func _test_save_v4_migration() -> int:
	var v4 := {
		"version": 4,
		"world_seed": 1793677679,
		"scene_path": "res://scenes/world.tscn",
		"playtime": 360.0,
		"player_hp": 150.0,
		"player_pos": [5.3, 0.0, -0.02],
		"coins": 0,
		"level_id": "village",
		"inventory": {"slots": []},
		"quest_states": {},
		"winter_stats": {},
		"timestamp_unix": 1796575298.0,
	}
	var file := FileAccess.open(SaveManager.slot_path(TEST_SLOT), FileAccess.WRITE)
	file.store_string(JSON.stringify(v4))
	file.close()
	var loaded := SaveManager.load_slot(TEST_SLOT)
	var ws: Dictionary = loaded.get("world_state", {}) if loaded.get("world_state", null) is Dictionary else {}
	var ok: bool = not loaded.is_empty() \
		and int(loaded.get("world_seed", 0)) == 1793677679 \
		and str(ws.get("level_id", "")) == "village" \
		and ws.has("inventory")
	SaveManager.delete_slot(TEST_SLOT)
	if ok:
		return 0
	_fail("миграция v4 не сработала: %s" % str(loaded))
	return 1


## Атомарная запись: после сохранения не остаётся временного файла.
func _test_atomic_write() -> int:
	SaveManager.save_slot(TEST_SLOT, {"world_seed": 1})
	var tmp_path: String = SaveManager.slot_path(TEST_SLOT) + SaveManager.TMP_SUFFIX
	var leftover: bool = FileAccess.file_exists(tmp_path)
	SaveManager.delete_slot(TEST_SLOT)
	if leftover:
		_fail("атомарная запись оставила временный файл")
		return 1
	return 0


## Загрузка зимнего мира: сид, позиция и HP из сейва + прогретые чанки.
func _test_pending_load_winter() -> int:
	GameFlow.pending_load = {
		"world_seed": 777,
		"scene_path": "res://scenes/winter_biome.tscn",
		"playtime": 42.0,
		"player_hp": 55.0,
		"player_pos": Vector3(30.0, 0.0, -20.0),
		"coins": 0,
		"world_state": {},
	}
	var winter: Node3D = WINTER_SCENE.instantiate()
	winter.set("world_seed", 0)      # должен быть перебит сидом из сейва
	add_child(winter)

	var failures: int = 0
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		_fail("зимний биом: игрок не заспавнен")
		return 1
	var player := players[0] as AdvancedPlayerController
	if absf(player.global_position.x - 30.0) > 0.5 or absf(player.global_position.z + 20.0) > 0.5:
		_fail("позиция игрока не восстановлена: %s" % str(player.global_position))
		failures += 1
	if not is_equal_approx(player.hp, 55.0):
		_fail("HP не восстановлены: %.0f" % player.hp)
		failures += 1
	var streamer := winter.get_node_or_null("ChunkStreamer")
	if streamer == null:
		_fail("зимний биом: нет ChunkStreamer")
		failures += 1
	else:
		var stats: Dictionary = streamer.call("get_stats")
		if int(stats["chunks"]) != 25:
			_fail("чанки не прогреты до первого кадра: %d" % int(stats["chunks"]))
			failures += 1

	winter.queue_free()
	await get_tree().process_frame
	return failures


## Пресет low: радиус чанков 1 → 3×3 = 9 чанков вокруг игрока.
func _test_quality_low_winter() -> int:
	SettingsManager.set_quality("low")
	var winter: Node3D = WINTER_SCENE.instantiate()
	winter.set("world_seed", 11)
	add_child(winter)
	var failures: int = 0
	var streamer := winter.get_node_or_null("ChunkStreamer")
	if streamer == null:
		_fail("low-пресет: нет ChunkStreamer")
		failures += 1
	else:
		var stats: Dictionary = streamer.call("get_stats")
		if int(stats["chunks"]) != 9:
			_fail("low-пресет: чанков %d, ожидалось 9" % int(stats["chunks"]))
			failures += 1
	winter.queue_free()
	await get_tree().process_frame
	SettingsManager.set_quality("medium")
	return failures


## Переходы туда-обратно: узлы чанков и мира освобождаются полностью.
func _test_transitions_no_leaks() -> int:
	var baseline: int = get_tree().get_node_count()
	for i in 2:
		var winter: Node3D = WINTER_SCENE.instantiate()
		winter.set("world_seed", 5)
		add_child(winter)
		await get_tree().process_frame
		await get_tree().process_frame
		winter.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	var after: int = get_tree().get_node_count()
	if absi(after - baseline) > 20:
		_fail("утечка узлов при переходах: %d -> %d" % [baseline, after])
		return 1
	return 0


func _fail(message: String) -> void:
	printerr("[game-loop-test] FAIL: " + message)
