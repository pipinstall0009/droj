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
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

## Слот автосейва: слот 0. Ручные сохранения в него тоже возможны.
const AUTOSAVE_SLOT: int = 0
## Интервал автосейва: 60 с. Компромисс: сейв раз в минуту не дорог
## (JSON < 1 КБ), а потеря при смерти ограничена минуты.
const AUTOSAVE_INTERVAL: float = 60.0

signal load_failed(slot: int)

var pending_load: Dictionary = {}
var playtime: float = 0.0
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


## Новая игра: чистый мир со случайным сидом.
func start_new_game() -> void:
	pending_load = {}
	playtime = 0.0
	_autosave_timer = 0.0
	_enter_world(WORLD_SCENE)


## Продолжить из слота. false — слот пуст/повреждён.
## Сцена берётся из самого сейва: деревня и зимний биом сохраняются разными.
func continue_game(slot: int) -> bool:
	var data := SaveManager.load_slot(slot)
	if data.is_empty():
		load_failed.emit(slot)
		return false
	pending_load = data
	playtime = float(data.get("playtime", 0.0))
	_autosave_timer = 0.0
	var scene_path: String = str(data.get("scene_path", WORLD_SCENE))
	_enter_world(scene_path)
	return true


## Вернуться в главное меню (из паузы, экрана смерти или победы).
func open_main_menu() -> void:
	# Автосейв на выходе: сохраняем состояние ДО паузы/смерти, если игрок жив.
	_autosave()
	pending_load = {}
	GameStateManager.change_state(GameStateManager.GameState.MAIN_MENU)
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


## Сцена забирает данные загрузки в _ready (ДО генерации мира).
func take_pending_load() -> Dictionary:
	var data := pending_load
	pending_load = {}
	return data


func quit_game() -> void:
	get_tree().quit()


## Автосейв в слот 0. Никогда не пишет мёртвое состояние: после смерти
## таймер не тикает, а выход в меню из экрана смерти сюда не доходит.
func _autosave() -> void:
	if GameStateManager.state == GameStateManager.GameState.GAME_OVER:
		return
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("get_save_data"):
		return
	SaveManager.save_slot(AUTOSAVE_SLOT, scene.call("get_save_data"))


func _enter_world(scene_path: String) -> void:
	# BOOT: на время смены сцены снимаем паузу; мир сам перейдёт в GAMEPLAY.
	GameStateManager.change_state(GameStateManager.GameState.BOOT)
	get_tree().change_scene_to_file(scene_path)
