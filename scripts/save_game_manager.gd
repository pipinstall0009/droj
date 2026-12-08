extends Node
## ============================================================================
## SAVE MANAGER — сохранения в 5 слотов (JSON, user://saves/slot_N.sav).
## Архитектура из спецификации, но на реальном API Godot 4.7:
##   • DirAccess вместо удалённого Directory;
##   • никаких ResourcePreloader-мифов: мир процедурный и собирается меньше
##     секунды, поэтому «восстановление» = сид мира + состояние игрока;
##   • превью слота — текстовые метаданные (дата, сид, наигранное время):
##     захват скриншота через readback в этом проекте документирован как
##     GPU-stall с порчей кадра (см. bug_tracker.gd).
## ============================================================================
## ВЕРСИИ ФОРМАТА
##   1 — базовый снимок (сид, сцена, HP, позиция, монеты);
##   2 — добавлен world_state (дельты мира относительно генерации);
##   3 — добавлены cleared_targets и total_targets: прогресс зачистки
##       восстанавливается, а не сбрасывается в ноль при загрузке.
##   4 — формат другой ветки проекта (level_id, inventory, quest_states,
##       winter_stats). Читается как есть: известные поля переносятся,
##       неизвестные сохраняются в world_state, чтобы не потерять данные.
## Старые версии мигрируются на месте при чтении: файл не перезаписывается,
## пока игрок сам не сохранится, поэтому откат на старый билд не ломает сейв.
## ============================================================================

const MAX_SLOTS: int = 5
const SAVE_VERSION: int = 4
const SAVE_DIR: String = "user://saves/"
## Временный файл атомарной записи: пишем сюда, затем переименовываем.
const TMP_SUFFIX: String = ".tmp"

signal save_completed(slot: int)
signal slot_list_updated


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func slot_path(slot: int) -> String:
	return SAVE_DIR + "slot_%d.sav" % slot


## Сохранить снимок игры в слот. Ключи: world_seed, scene_path, playtime,
## player_hp, player_pos (Vector3), coins, world_state, cleared_targets,
## total_targets. Отсутствующие ключи берутся по умолчанию.
func save_slot(slot: int, data: Dictionary) -> bool:
	if slot < 0 or slot >= MAX_SLOTS:
		push_error("[SaveManager] неверный номер слота: %d" % slot)
		return false
	var pos: Vector3 = data.get("player_pos", Vector3.ZERO)
	var record := {
		"version": SAVE_VERSION,
		"world_seed": int(data.get("world_seed", 0)),
		"scene_path": str(data.get("scene_path", "res://scenes/world.tscn")),
		"playtime": float(data.get("playtime", 0.0)),
		"player_hp": float(data.get("player_hp", 0.0)),
		"player_pos": [pos.x, pos.y, pos.z],
		"coins": int(data.get("coins", 0)),
		"world_state": data.get("world_state", {}),
		"cleared_targets": int(data.get("cleared_targets", 0)),
		"total_targets": int(data.get("total_targets", 0)),
		"level_id": str(data.get("level_id", "")),
		"timestamp_unix": Time.get_unix_time_from_system(),
	}
	if not _write_atomic(slot_path(slot), JSON.stringify(record)):
		return false
	save_completed.emit(slot)
	slot_list_updated.emit()
	return true


## Атомарная запись: сначала во временный файл, затем переименование.
## Обрыв питания посреди записи не оставит полупустой сейв вместо старого.
func _write_atomic(path: String, text: String) -> bool:
	var tmp_path: String = path + TMP_SUFFIX
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("[SaveManager] не удалось открыть %s (ошибка %d)" % [
			tmp_path, FileAccess.get_open_error(),
		])
		return false
	file.store_string(text)
	file.close()
	var err: Error = DirAccess.rename_absolute(tmp_path, path)
	if err != OK:
		push_error("[SaveManager] не удалось заменить %s (ошибка %d)" % [path, err])
		DirAccess.remove_absolute(tmp_path)
		return false
	return true


## Загрузить слот. Пустой Dictionary — слота нет или он повреждён.
func load_slot(slot: int) -> Dictionary:
	if slot < 0 or slot >= MAX_SLOTS:
		return {}
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed == null or not (parsed is Dictionary):
		push_error("[SaveManager] повреждённый слот %d" % slot)
		return {}
	var data: Dictionary = parsed
	var version: int = int(data.get("version", -1))
	if version < 1 or version > SAVE_VERSION:
		push_error("[SaveManager] неподдерживаемая версия сохранения в слоте %d: %d" % [slot, version])
		return {}
	data = _migrate(data, version)
	var pos_arr: Array = data.get("player_pos", [0.0, 0.0, 0.0])
	if pos_arr.size() == 3:
		data["player_pos"] = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	else:
		data["player_pos"] = Vector3.ZERO
	return data


## Привести старый сейв к текущей версии. Каждый шаг — отдельная функция,
## чтобы следующая версия добавляла только свой шаг, не трогая предыдущие.
func _migrate(data: Dictionary, from_version: int) -> Dictionary:
	var version: int = from_version
	if version < 2:
		# v1 → v2: в старых сейвах нет world_state — дополняем пустым.
		data["world_state"] = {}
		version = 2
	if version < 3:
		# v2 → v3: прогресс зачистки жил только в world_state деревни.
		# Достаём его оттуда, чтобы зимний биом тоже его увидел.
		var world_state: Dictionary = data.get("world_state", {}) if data.get("world_state", null) is Dictionary else {}
		data["cleared_targets"] = int(world_state.get("cleared_targets", 0))
		data["total_targets"] = int(world_state.get("total_targets", 0))
		version = 3
	if version < 4:
		# v3 → v4: формат другой ветки. Известные поля уже совпадают по именам,
		# остальное (инвентарь, квесты, статистика) уходит в world_state.
		version = 4
	# Поля чужой ветки переносим независимо от номера версии: сейв v4 уже
	# содержит их на верхнем уровне, и без переноса они бы потерялись.
	var ws: Dictionary = data.get("world_state", {}) if data.get("world_state", null) is Dictionary else {}
	for key in ["level_id", "inventory", "quest_states", "winter_stats",
			"loot_collected", "enemies_killed", "player_hp_max"]:
		if data.has(key) and not ws.has(key):
			ws[key] = data[key]
	data["world_state"] = ws
	if not (data.get("world_state", null) is Dictionary):
		data["world_state"] = {}
	data["version"] = version
	return data


func has_any_save() -> bool:
	for i in MAX_SLOTS:
		if FileAccess.file_exists(slot_path(i)):
			return true
	return false


## Номер самого свежего слота или -1, если сохранений нет.
func most_recent_slot() -> int:
	var best: int = -1
	var best_time: float = -1.0
	for meta in get_slot_list():
		if meta["exists"] and float(meta["timestamp_unix"]) > best_time:
			best_time = float(meta["timestamp_unix"])
			best = int(meta["slot"])
	return best


## Метаданные всех слотов по порядку (для списков в UI).
func get_slot_list() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in MAX_SLOTS:
		var entry := {
			"slot": i,
			"exists": false,
			"timestamp_unix": 0.0,
			"playtime": 0.0,
			"world_seed": 0,
			"cleared_targets": 0,
			"total_targets": 0,
		}
		if FileAccess.file_exists(slot_path(i)):
			var data := load_slot(i)
			if not data.is_empty():
				entry["exists"] = true
				entry["timestamp_unix"] = float(data.get("timestamp_unix", 0.0))
				entry["playtime"] = float(data.get("playtime", 0.0))
				entry["world_seed"] = int(data.get("world_seed", 0))
				entry["cleared_targets"] = int(data.get("cleared_targets", 0))
				entry["total_targets"] = int(data.get("total_targets", 0))
		result.append(entry)
	return result


func delete_slot(slot: int) -> void:
	if slot < 0 or slot >= MAX_SLOTS:
		return
	var path := slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
		slot_list_updated.emit()
