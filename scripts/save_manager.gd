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

const MAX_SLOTS: int = 5
## Версия 2: добавлено поле world_state (дельты мира относительно генерации).
## Версия 1 (без world_state) при загрузке мигрируется на месте.
const SAVE_VERSION: int = 2
const SAVE_DIR: String = "user://saves/"

signal save_completed(slot: int)
signal slot_list_updated


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func slot_path(slot: int) -> String:
	return SAVE_DIR + "slot_%d.sav" % slot


## Сохранить снимок игры в слот. Ключи: world_seed, scene_path, playtime,
## player_hp, player_pos (Vector3), coins.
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
		"timestamp_unix": Time.get_unix_time_from_system(),
	}
	var file := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if file == null:
		push_error("[SaveManager] не удалось открыть %s (ошибка %d)" % [
			slot_path(slot), FileAccess.get_open_error(),
		])
		return false
	file.store_string(JSON.stringify(record))
	file.close()
	save_completed.emit(slot)
	slot_list_updated.emit()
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
	# Миграция v1 → v2: в старых сейвах нет world_state — дополняем пустым.
	if version < 2:
		data["world_state"] = {}
		data["version"] = SAVE_VERSION
	if not (data.get("world_state", null) is Dictionary):
		data["world_state"] = {}
	var pos_arr: Array = data.get("player_pos", [0.0, 0.0, 0.0])
	if pos_arr.size() == 3:
		data["player_pos"] = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	else:
		data["player_pos"] = Vector3.ZERO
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
		}
		if FileAccess.file_exists(slot_path(i)):
			var data := load_slot(i)
			if not data.is_empty():
				entry["exists"] = true
				entry["timestamp_unix"] = float(data.get("timestamp_unix", 0.0))
				entry["playtime"] = float(data.get("playtime", 0.0))
				entry["world_seed"] = int(data.get("world_seed", 0))
		result.append(entry)
	return result


func delete_slot(slot: int) -> void:
	var path := slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
		slot_list_updated.emit()
