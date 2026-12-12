extends Node
## ============================================================================
## INVENTORY MANAGER — автолоад "InventoryManager".
## Слоты, стеки, вес, перенос предметов. Не знает про UI: HUD читает данные
## через сигналы и геттеры, а действия (drag&drop) приходят методами.
##
## Контракт для HUD:
##   get_slot(index) -> Dictionary  {"id", "name", "icon", "count", "weight"}
##   total_weight() / max_weight
##   inventory_changed(slot_index)  (-1 = перерисовать всё)
##   weight_changed(total, capacity)
## ============================================================================

signal inventory_changed(slot_index: int)
signal weight_changed(total: float, capacity: float)
signal item_added(item_id: StringName, count: int)
signal item_removed(item_id: StringName, count: int)
signal inventory_full(item_id: StringName)

## Перерисовать все слоты (slot_index в inventory_changed).
const FULL_REFRESH: int = -1
const DEFAULT_SLOT_COUNT: int = 24
const DEFAULT_MAX_WEIGHT: float = 40.0

## Каталог предметов: id -> описание. Вес — на одну единицу.
const ITEM_CATALOG: Dictionary[StringName, Dictionary] = {
	&"health_potion": {"name": "Зелье лечения", "weight": 0.4, "max_stack": 10, "icon": "res://assets/icons/potion.svg"},
	&"coin": {"name": "Монета", "weight": 0.01, "max_stack": 999, "icon": "res://assets/icons/coin.svg"},
	&"gem": {"name": "Самоцвет", "weight": 0.05, "max_stack": 99, "icon": "res://assets/icons/gem.svg"},
	&"wood": {"name": "Древесина", "weight": 1.2, "max_stack": 20, "icon": "res://assets/icons/wood.svg"},
	&"cloth": {"name": "Ткань", "weight": 0.3, "max_stack": 20, "icon": "res://assets/icons/cloth.svg"},
	&"torch": {"name": "Факел", "weight": 0.8, "max_stack": 5, "icon": "res://assets/icons/torch.svg"},
	&"rifle_ammo": {"name": "Патроны для винтовки", "weight": 0.05, "max_stack": 50, "icon": "res://assets/icons/torch.svg"},
}

var slot_count: int = DEFAULT_SLOT_COUNT
var max_weight: float = DEFAULT_MAX_WEIGHT

## Слоты: индекс -> {"id": StringName, "count": int} либо пустой {}.
var _slots: Array[Dictionary] = []
var _icon_cache: Dictionary[StringName, Texture2D] = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_reset_slots()

func _reset_slots() -> void:
	_slots.clear()
	_slots.resize(slot_count)
	for i: int in slot_count:
		_slots[i] = {}

# --- Чтение -----------------------------------------------------------------

## Данные слота для UI. Пустой слот — пустой словарь.
func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= _slots.size():
		return {}
	var slot: Dictionary = _slots[index]
	if slot.is_empty():
		return {}
	var item_id: StringName = slot["id"]
	var meta: Dictionary = ITEM_CATALOG.get(item_id, {})
	var count: int = int(slot["count"])
	return {
		"id": item_id,
		"name": str(meta.get("name", String(item_id))),
		"icon": _icon_for(item_id),
		"count": count,
		"weight": float(meta.get("weight", 0.0)) * float(count),
	}

func get_slot_count() -> int:
	return _slots.size()

func total_weight() -> float:
	var total: float = 0.0
	for slot: Dictionary in _slots:
		if slot.is_empty():
			continue
		var meta: Dictionary = ITEM_CATALOG.get(slot["id"], {})
		total += float(meta.get("weight", 0.0)) * float(slot["count"])
	return total

func count_of(item_id: StringName) -> int:
	var total: int = 0
	for slot: Dictionary in _slots:
		if not slot.is_empty() and slot["id"] == item_id:
			total += int(slot["count"])
	return total

func has_item(item_id: StringName, count: int = 1) -> bool:
	return count_of(item_id) >= count

## Снимок для сохранения: только непустые слоты.
func get_save_data() -> Array:
	var data: Array = []
	for i: int in _slots.size():
		if _slots[i].is_empty():
			continue
		data.append({"slot": i, "id": String(_slots[i]["id"]), "count": int(_slots[i]["count"])})
	return data

func apply_save_data(data: Array) -> void:
	_reset_slots()
	for entry: Variant in data:
		if not (entry is Dictionary):
			continue
		var dict: Dictionary = entry
		var index: int = int(dict.get("slot", -1))
		if index < 0 or index >= _slots.size():
			continue
		var item_id := StringName(str(dict.get("id", "")))
		if item_id == &"":
			continue
		_slots[index] = {"id": item_id, "count": maxi(1, int(dict.get("count", 1)))}
	inventory_changed.emit(FULL_REFRESH)
	weight_changed.emit(total_weight(), max_weight)

# --- Запись -----------------------------------------------------------------

## Добавить предметы: сначала в существующие стеки, затем в пустые слоты.
## Возвращает сколько НЕ поместилось.
func add_item(item_id: StringName, count: int = 1) -> int:
	if count <= 0 or not ITEM_CATALOG.has(item_id):
		push_warning("[Inventory] Неизвестный предмет: %s" % item_id)
		return count
	var meta: Dictionary = ITEM_CATALOG[item_id]
	var max_stack: int = int(meta.get("max_stack", 1))
	var unit_weight: float = float(meta.get("weight", 0.0))
	var remaining: int = count
	var touched: Array[int] = []

	# 1. Дозаполняем существующие стеки.
	for i: int in _slots.size():
		if remaining <= 0:
			break
		var slot: Dictionary = _slots[i]
		if slot.is_empty() or slot["id"] != item_id:
			continue
		var space: int = max_stack - int(slot["count"])
		if space <= 0:
			continue
		var moved: int = mini(space, remaining)
		slot["count"] = int(slot["count"]) + moved
		remaining -= moved
		touched.append(i)

	# 2. Открываем новые слоты, пока хватает места по весу.
	for i: int in _slots.size():
		if remaining <= 0:
			break
		if not _slots[i].is_empty():
			continue
		var can_take: int = mini(max_stack, remaining)
		if unit_weight > 0.0:
			var free_weight: float = max_weight - total_weight()
			can_take = mini(can_take, int(floor(free_weight / unit_weight)))
		if can_take <= 0:
			break
		_slots[i] = {"id": item_id, "count": can_take}
		remaining -= can_take
		touched.append(i)

	for index: int in touched:
		inventory_changed.emit(index)
	if not touched.is_empty():
		weight_changed.emit(total_weight(), max_weight)
		item_added.emit(item_id, count - remaining)
	if remaining > 0:
		inventory_full.emit(item_id)
	return remaining

## Убрать предметы. Возвращает сколько НЕ удалось убрать.
func remove_item(item_id: StringName, count: int = 1) -> int:
	var remaining: int = count
	for i: int in _slots.size():
		if remaining <= 0:
			break
		var slot: Dictionary = _slots[i]
		if slot.is_empty() or slot["id"] != item_id:
			continue
		var taken: int = mini(int(slot["count"]), remaining)
		slot["count"] = int(slot["count"]) - taken
		remaining -= taken
		if int(slot["count"]) <= 0:
			_slots[i] = {}
		inventory_changed.emit(i)
	if remaining < count:
		weight_changed.emit(total_weight(), max_weight)
		item_removed.emit(item_id, count - remaining)
	return remaining

## Перенос/обмен между слотами. Возвращает false, если перенос невозможен.
func move_item(from_index: int, to_index: int) -> bool:
	if from_index == to_index:
		return false
	if from_index < 0 or to_index < 0:
		return false
	if from_index >= _slots.size() or to_index >= _slots.size():
		return false
	var source: Dictionary = _slots[from_index]
	if source.is_empty():
		return false
	var target: Dictionary = _slots[to_index]

	# Пустой слот — просто переносим.
	if target.is_empty():
		_slots[to_index] = source
		_slots[from_index] = {}
		inventory_changed.emit(from_index)
		inventory_changed.emit(to_index)
		return true

	# Тот же предмет — сливаем стеки.
	if target["id"] == source["id"]:
		var max_stack: int = int(ITEM_CATALOG.get(source["id"], {}).get("max_stack", 1))
		var space: int = max_stack - int(target["count"])
		if space <= 0:
			return false
		var moved: int = mini(space, int(source["count"]))
		target["count"] = int(target["count"]) + moved
		source["count"] = int(source["count"]) - moved
		if int(source["count"]) <= 0:
			_slots[from_index] = {}
		inventory_changed.emit(from_index)
		inventory_changed.emit(to_index)
		return true

	# Разные предметы — обмен местами.
	_slots[to_index] = source
	_slots[from_index] = target
	inventory_changed.emit(from_index)
	inventory_changed.emit(to_index)
	return true

func clear() -> void:
	_reset_slots()
	inventory_changed.emit(FULL_REFRESH)
	weight_changed.emit(0.0, max_weight)

# --- Иконки -----------------------------------------------------------------

## Иконка предмета; если файла нет — null, и UI рисует букву-заглушку.
func _icon_for(item_id: StringName) -> Texture2D:
	if _icon_cache.has(item_id):
		return _icon_cache[item_id]
	var path: String = str(ITEM_CATALOG.get(item_id, {}).get("icon", ""))
	var texture: Texture2D = null
	if not path.is_empty() and ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	_icon_cache[item_id] = texture
	return texture
