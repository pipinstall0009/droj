extends Node
## ============================================================================
## GAME FLOW — координатор переходов меню ↔ игра ↔ выход.
## Состояниями владеет GameStateManager (он уже прошит по всей игре:
## игрок, UI, пауза), поэтому GameFlow не дублирует стейт-машину, а только:
##   • меняет сцены (главное меню ↔ мир ↔ зимний биом);
##   • считает наигранное время в GAMEPLAY (пауза не засчитывается);
##   • передаёт данные сохранения в сцену через pending_load;
##   • делает автосейв: раз в 60 с в активной игре и при выходе в меню,
##     НО никогда — когда игрок мёртв (иначе смертельное состояние
##     затёрло бы последнюю хорошую точку).
## ============================================================================

## Единый мир: деревня S0 + зоны S1–S5 в одной сцене (зимний биом).
## Старая scenes/world.tscn осталась как legacy-сцена для автотестов.
const WORLD_SCENE: String = "res://scenes/winter_biome.tscn"
const LEGACY_SCENE: String = "res://scenes/world.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

## Локации, доступные из главного меню. Порядок = порядок переключения
## кнопкой «ЛОКАЦИЯ»; первая — та, что запускается по умолчанию.
const TEST_FIELD_SCENE: String = "res://scenes/locations/test_field_location.tscn"

const LOCATIONS: Array[Dictionary] = [
	{
		"scene": WORLD_SCENE,
		"title": "ЕДИНЫЙ МИР",
		"subtitle": "зимняя ночь · 6 зон · 12 целей",
	},
	{
		"scene": LEGACY_SCENE,
		"title": "ДЕРЕВНЯ",
		"subtitle": "старая сцена · 8 роботов",
	},
	{
		"scene": TEST_FIELD_SCENE,
		"title": "ТЕСТОВОЕ ПОЛЕ",
		"subtitle": "процедурная локация · погода · время суток · зоны",
	},
]
## Выбранная в меню локация (индекс в LOCATIONS). Живёт в автолоаде,
## поэтому переживает возврат из игры в меню.
var selected_location: int = 0

## Слот автосейва: слот 0. Ручные сохранения в него тоже возможны.
const AUTOSAVE_SLOT: int = 0
## Интервал автосейва: 60 с. Компромисс: сейв раз в минуту не дорог
## (JSON < 1 КБ), а потеря при смерти ограничена минуты.
const AUTOSAVE_INTERVAL: float = 60.0

signal load_failed(slot: int)
signal game_loaded(slot: int)

var pending_load: Dictionary = {}
var playtime: float = 0.0
## Слот, из которого загружена текущая игра. -1 — новая игра.
## Нужен, чтобы «Сохранить» в паузе по умолчанию писало в тот же слот.
var current_slot: int = -1
var _autosave_timer: float = 0.0


func _process(delta: float) -> void:
	# Время и автосейв тикают только в активной игре (не на паузе и не
	# на экранах смерти/победы): пауза — это не сыгранное время.
	if not GameStateManager.is_gameplay_active():
		return
	playtime += delta
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		_autosave()


## Новая игра: чистый мир со случайным сидом в выбранной локации.
func start_new_game() -> void:
	pending_load = {}
	playtime = 0.0
	current_slot = -1
	_autosave_timer = 0.0
	InventoryManager.clear()
	QuestManager.reset_to_defaults()
	_enter_world(current_location()["scene"])


## Текущая выбранная локация (словарь из LOCATIONS).
func current_location() -> Dictionary:
	return LOCATIONS[clampi(selected_location, 0, LOCATIONS.size() - 1)]


## Переключить локацию по кругу и вернуть новую (для подписи в меню).
func cycle_location() -> Dictionary:
	selected_location = (clampi(selected_location, 0, LOCATIONS.size() - 1) + 1) % LOCATIONS.size()
	return current_location()


## Продолжить из слота. false — слот пуст/повреждён.
## Сцена берётся из самого сейва: деревня и зимний биом сохраняются разными.
func continue_game(slot: int) -> bool:
	var data := SaveManager.load_slot(slot)
	if data.is_empty():
		load_failed.emit(slot)
		return false
	pending_load = data
	playtime = float(data.get("playtime", 0.0))
	current_slot = slot
	_autosave_timer = 0.0
	_restore_managers(data)
	var scene_path: String = str(data.get("scene_path", WORLD_SCENE))
	_enter_world(scene_path)
	game_loaded.emit(slot)
	return true


## Продолжить с самого свежего слота (кнопка «Продолжить» в главном меню).
func continue_latest() -> bool:
	var slot: int = SaveManager.most_recent_slot()
	if slot < 0:
		return false
	return continue_game(slot)


## Сохранить текущую игру в слот. Возвращает false, если сохранять нечего
## (нет активной сцены с get_save_data) или запись не удалась.
func save_current(slot: int) -> bool:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("get_save_data"):
		return false
	var ok: bool = SaveManager.save_slot(slot, _collect_save_data(scene))
	if ok:
		current_slot = slot
	return ok


## Снимок мира + данные менеджеров. Инвентарь и задания живут в автолоадах,
## поэтому дописываются в world_state, не меняя контракт сцены.
func _collect_save_data(scene: Node) -> Dictionary:
	var data: Dictionary = scene.call("get_save_data")
	var world_state: Dictionary = data.get("world_state", {}) if data.get("world_state", null) is Dictionary else {}
	world_state["inventory"] = InventoryManager.get_save_data()
	world_state["quests"] = QuestManager.get_save_data()
	data["world_state"] = world_state
	return data


## Восстановить менеджеры из загруженного сейва (после смены сцены).
func _restore_managers(data: Dictionary) -> void:
	var world_state: Dictionary = data.get("world_state", {}) if data.get("world_state", null) is Dictionary else {}
	var inventory_data: Variant = world_state.get("inventory", [])
	if inventory_data is Array:
		InventoryManager.apply_save_data(inventory_data)
	var quest_data: Variant = world_state.get("quests", {})
	if quest_data is Dictionary:
		QuestManager.apply_save_data(quest_data)


## Вернуться в главное меню (из паузы, экрана смерти или победы).
func open_main_menu() -> void:
	# Автосейв на выходе: сохраняем состояние ДО паузы/смерти, если игрок жив.
	_autosave()
	pending_load = {}
	current_slot = -1
	GameStateManager.change_state(GameStateManager.GameState.MAIN_MENU)
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


## Сцена забирает данные загрузки в _ready (ДО генерации мира).
func take_pending_load() -> Dictionary:
	var data := pending_load
	pending_load = {}
	return data


func quit_game() -> void:
	# Выход из игры — тоже точка сохранения: иначе последние минуты теряются.
	_autosave()
	get_tree().quit()


## Автосейв в слот 0. Никогда не пишет мёртвое состояние: после смерти
## таймер не тикает, а выход в меню из экрана смерти сюда не доходит.
func _autosave() -> void:
	if GameStateManager.state == GameStateManager.GameState.GAME_OVER:
		return
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("get_save_data"):
		return
	SaveManager.save_slot(AUTOSAVE_SLOT, _collect_save_data(scene))


func _enter_world(scene_path: String) -> void:
	# BOOT: на время смены сцены снимаем паузу; мир сам перейдёт в GAMEPLAY.
	GameStateManager.change_state(GameStateManager.GameState.BOOT)
	get_tree().change_scene_to_file(scene_path)
