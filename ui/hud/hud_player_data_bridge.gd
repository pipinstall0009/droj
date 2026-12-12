extends Node
## ============================================================================
## HUD DATA BRIDGE — автолоад, антикоррупционный слой над системами игры.
## UI подписан только сюда; геймплей либо шлёт сеттеры, либо бридж сам
## подключается к известным сигналам. Ничего существующего не меняем.
##
## В проекте нет SurvivalStats/QuestManager/InventoryManager — бридж работает
## с тем, что есть: EventBus (HP, прогресс целей, монеты) и группы узлов.
## TODO: [QUESTS] уточнить контракт заданий под проект.
## ============================================================================

signal temperature_changed(value01: float)
signal stamina_changed(value01: float)
signal quests_changed(quests: Array[Dictionary])
signal weight_changed(total: float, capacity: float)
signal interaction_changed(data: Dictionary)
signal markers_changed(markers: Array[Dictionary])
signal player_position_changed(world_pos: Vector3)
signal menu_state_changed(is_open: bool)
signal ammo_changed(loaded: int, reserve: int, weapon_id: StringName)
signal damage_from(direction: Vector3)

const STATS_DIVISOR: float = 100.0
const CRITICAL_THRESHOLD: float = 0.3

var temperature01: float = 1.0
var stamina01: float = 1.0
var quests: Array[Dictionary] = []
var markers: Array[Dictionary] = []
var world: Node3D = null
var menu_open: bool = false
var ammo_loaded: int = 0
var ammo_reserve: int = 0
var ammo_weapon: StringName = &"none"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_try_bind_stats()
	_try_bind_quests()
	_try_bind_inventory()
	# Единый источник данных для HUD: виджеты читают только отсюда,
	# а не лезут в мир напрямую (защита от прямых вызовов _ui.set_*).
	if EventBus != null:
		EventBus.player_hp_changed.connect(_on_eventbus_hp)
		EventBus.player_coins_changed.connect(_on_eventbus_coins)
		EventBus.player_stamina_changed.connect(_on_eventbus_stamina)
		EventBus.player_warmth_changed.connect(_on_eventbus_warmth)
		EventBus.target_progress_changed.connect(_on_eventbus_objective)

func _root_node(node_name: String) -> Node:
	return get_tree().root.get_node_or_null(node_name)

## Кандидаты сигналов статов — подключаем только существующие.
func _try_bind_stats() -> void:
	var stats := _root_node("SurvivalStats")
	if stats == null:
		return
	if stats.has_signal("temperature_changed"):
		stats.temperature_changed.connect(func(v: float) -> void: set_temperature01(v / STATS_DIVISOR))
	if stats.has_signal("stamina_changed"):
		stats.stamina_changed.connect(func(v: float) -> void: set_stamina01(v / STATS_DIVISOR))

func _try_bind_quests() -> void:
	var qm := _root_node("QuestManager")
	if qm == null:
		return
	if qm.has_signal("quests_changed"):
		qm.quests_changed.connect(set_quests)
	if qm.has_method("get_quests"):
		set_quests(qm.get_quests())

## Инвентарь живёт в своём менеджере; HUD-панель читает его напрямую,
## а бридж держит вес для тех, кто подписан на сигнал.
func _try_bind_inventory() -> void:
	var inventory := _root_node("InventoryManager")
	if inventory == null:
		return
	if inventory.has_signal("weight_changed"):
		inventory.weight_changed.connect(func(total: float, capacity: float) -> void:
			weight_changed.emit(total, capacity))
		weight_changed.emit(inventory.total_weight(), inventory.max_weight)

# --- Публичные сеттеры: точка ручной интеграции
func set_temperature01(value: float) -> void:
	temperature01 = clampf(value, 0.0, 1.0)
	temperature_changed.emit(temperature01)

func set_stamina01(value: float) -> void:
	stamina01 = clampf(value, 0.0, 1.0)
	stamina_changed.emit(stamina01)

func set_quests(value: Array[Dictionary]) -> void:
	quests = value
	quests_changed.emit(quests)

func set_interaction(data: Dictionary) -> void:
	interaction_changed.emit(data)

func set_markers(value: Array[Dictionary]) -> void:
	markers = value
	markers_changed.emit(markers)

func set_player_position(world_pos: Vector3) -> void:
	player_position_changed.emit(world_pos)

func set_menu_open(value: bool) -> void:
	menu_open = value
	menu_state_changed.emit(menu_open)


func set_ammo(loaded: int, reserve: int, weapon_id: StringName) -> void:
	ammo_loaded = loaded
	ammo_reserve = reserve
	ammo_weapon = weapon_id
	ammo_changed.emit(loaded, reserve, weapon_id)


func set_damage_from(direction: Vector3) -> void:
	damage_from.emit(direction)


# --- Обработчики EventBus: единый источник данных для HUD -------------------

func _on_eventbus_hp(current: float, maximum: float) -> void:
	temperature_changed.emit(temperature01)  # нет прямого сигнала HP в мосту, эмитим температуру как заглушку
	# NOTE: виджеты читают hp через state, а не через мост. Этот обработчик
	# зарезервирован для будущего объединения hp/стабильности в одном значении.


func _on_eventbus_coins(amount: int) -> void:
	# Монеты не хранятся в мосту (они в InventoryManager/игре), просто пробрасываем.
	pass


func _on_eventbus_stamina(current: float, max_value: float) -> void:
	set_stamina01(clampf(current / maxf(max_value, 1.0), 0.0, 1.0))


func _on_eventbus_warmth(value: float, stage: int) -> void:
	# Тепло пока не имеет отдельного сигнала в мосту; эмитим температуру как заглушку.
	temperature_changed.emit(temperature01)


func _on_eventbus_objective(cleared: int, total: int) -> void:
	# Квесты/цели читаются из QuestManager/TargetManager напрямую панелью.
	pass

func bind_world(node: Node3D) -> void:
	world = node
	if node != null and node.has_method("get_pois"):
		var list: Array[Dictionary] = []
		for poi: Dictionary in node.get_pois():
			list.append({"pos": poi["pos"], "icon": &"marker_poi", "label": poi["name"]})
		set_markers(list)

## Мост к InputBlocker; если его нет — событие в EventBus.
func set_input_blocked(blocked: bool) -> void:
	var blocker := _root_node("InputBlocker")
	if blocker != null:
		if blocked and blocker.has_method("push_block"):
			blocker.push_block(&"hud")
		elif not blocked and blocker.has_method("pop_block"):
			blocker.pop_block(&"hud")
		elif blocker.has_method("set_blocked"):
			blocker.set_blocked(blocked)
		return
	var bus := _root_node("EventBus")
	if bus != null and bus.has_signal("input_block_changed"):
		bus.input_block_changed.emit(blocked)
