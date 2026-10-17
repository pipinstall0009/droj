extends Node
## ============================================================================
## GAME FLOW — координатор переходов меню ↔ игра ↔ выход.
## Состояниями владеет GameStateManager (он уже прошит по всей игре:
## игрок, UI, пауза), поэтому GameFlow не дублирует стейт-машину, а только:
##   • меняет сцены (главное меню ↔ мир);
##   • считает наигранное время в GAMEPLAY;
##   • передаёт данные сохранения в мир через pending_load (сид → раскладка,
##     HP/позиция/монеты → игрок).
## Отдельный экран загрузки не нужен: процедурный мир собирается < 1 с.
## ============================================================================

const WORLD_SCENE: String = "res://scenes/world.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

signal load_failed(slot: int)

var pending_load: Dictionary = {}
var playtime: float = 0.0


func _process(delta: float) -> void:
	if GameStateManager.is_gameplay_active():
		playtime += delta


## Новая игра: чистый мир со случайным сидом.
func start_new_game() -> void:
	pending_load = {}
	playtime = 0.0
	_enter_world()


## Продолжить из слота. false — слот пуст/повреждён.
func continue_game(slot: int) -> bool:
	var data := SaveManager.load_slot(slot)
	if data.is_empty():
		load_failed.emit(slot)
		return false
	pending_load = data
	playtime = float(data.get("playtime", 0.0))
	_enter_world()
	return true


## Вернуться в главное меню (из паузы или экрана смерти).
func open_main_menu() -> void:
	pending_load = {}
	GameStateManager.change_state(GameStateManager.GameState.MAIN_MENU)
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


## Мир забирает данные загрузки в _ready (ДО генерации раскладки).
func take_pending_load() -> Dictionary:
	var data := pending_load
	pending_load = {}
	return data


func quit_game() -> void:
	get_tree().quit()


func _enter_world() -> void:
	# BOOT: на время смены сцены снимаем паузу; мир сам перейдёт в GAMEPLAY.
	GameStateManager.change_state(GameStateManager.GameState.BOOT)
	get_tree().change_scene_to_file(WORLD_SCENE)
