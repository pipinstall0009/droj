extends CanvasLayer
## ============================================================================
## UI MANAGER — центральный контроллер системы меню.
## Управляет инстансами экранов, InputBlocker и клавишей Escape.
## Узлы InputBlocker и ScreenContainer создаются в коде: автолоад не имеет
## собственной сцены, поэтому @onready на $Node здесь не работает.
## ============================================================================

## Пути к сценам экранов.
const SCENE_MAIN := "res://scenes/ui/main_menu.tscn"
const SCENE_SETTINGS := "res://scenes/ui/settings_menu.tscn"
const SCENE_PAUSE := "res://scenes/ui/pause_menu.tscn"
const SCENE_SAVES := "res://scenes/ui/save_load_menu.tscn"

var input_blocker: Control
var screen_container: Control

var _screen_scenes: Dictionary = {}
var _screen_instances: Dictionary = {}
var _current_screen: MenuScreen = null
var _settings: SettingsData = null
var _is_blocked: bool = false
## Параметры для следующего on_enter: сбрасываются после открытия экрана.
var _pending_params: Dictionary = {}

signal screen_opened(state)
signal screen_closed(state)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_build_nodes()

	_settings = SettingsData.new()
	_settings.load()
	_settings.apply()

	_register_screen(MenuStateMachine.MenuState.MAIN, SCENE_MAIN)
	_register_screen(MenuStateMachine.MenuState.SETTINGS, SCENE_SETTINGS)
	_register_screen(MenuStateMachine.MenuState.PAUSED, SCENE_PAUSE)
	_register_screen(MenuStateMachine.MenuState.SAVES, SCENE_SAVES)

	MenuStateMachine.state_changed.connect(_on_menu_state_changed)
	MenuStateMachine.back_pressed.connect(_on_back_pressed)

## Создаёт контейнер экранов и блокировщик ввода.
func _build_nodes() -> void:
	screen_container = Control.new()
	screen_container.name = "ScreenContainer"
	screen_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_container)

	input_blocker = Control.new()
	input_blocker.name = "InputBlocker"
	input_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	input_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	input_blocker.visible = false
	add_child(input_blocker)

func _register_screen(state: MenuStateMachine.MenuState, scene_path: String) -> void:
	var scene: PackedScene = load(scene_path)
	if scene == null:
		push_error("UIManager: не удалось загрузить сцену %s для состояния %s." % [scene_path, str(state)])
		return
	_screen_scenes[state] = scene

## Открыть состояние (экран) через MenuStateMachine.
## params доходят до MenuScreen.on_enter (например, {"mode": "save"} для слотов).
func open_state(state: MenuStateMachine.MenuState, params: Dictionary = {}) -> void:
	if state == MenuStateMachine.current_state:
		return
	_pending_params = params
	MenuStateMachine.push_state(state)

## Закрыть текущее состояние (вернуть назад).
func close_current() -> void:
	MenuStateMachine.pop_state()

## Открыть паузу из игры.
func open_pause_menu() -> void:
	if MenuStateMachine.is_state(MenuStateMachine.MenuState.PAUSED):
		return
	MenuStateMachine.push_state(MenuStateMachine.MenuState.PAUSED)

## Снять паузу.
func close_pause_menu() -> void:
	if not MenuStateMachine.is_state(MenuStateMachine.MenuState.PAUSED):
		return
	MenuStateMachine.pop_state()
	# Возвращаем игру в активное состояние: иначе GameStateManager останется
	# в PAUSE_MENU и мир не продолжит тикать.
	if GameStateManager.state == GameStateManager.GameState.PAUSE_MENU:
		GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)

func _on_menu_state_changed(prev_state: MenuStateMachine.MenuState, curr_state: MenuStateMachine.MenuState) -> void:
	if _current_screen != null:
		_current_screen.on_exit()
		_current_screen = null

	var screen := _get_screen_instance(curr_state)
	if screen == null:
		push_error("UIManager: экран для состояния %s не найден." % str(curr_state))
		return

	_current_screen = screen
	if screen.get_parent() == null:
		screen_container.add_child(screen)
	screen.on_enter(_pending_params)
	_pending_params = {}
	screen_opened.emit(curr_state)

	# Ввод блокируется только на паузе: главное меню — самостоятельная сцена.
	_input_block(curr_state == MenuStateMachine.MenuState.PAUSED)

func _on_back_pressed() -> void:
	# Escape: PAUSED -> resume; подэкраны -> pop; MAIN -> ничего.
	if MenuStateMachine.is_state(MenuStateMachine.MenuState.MAIN):
		return
	if MenuStateMachine.is_state(MenuStateMachine.MenuState.PAUSED):
		close_pause_menu()
		return
	if _current_screen != null:
		_current_screen.back_requested.emit()

func _get_screen_instance(state: MenuStateMachine.MenuState) -> MenuScreen:
	if _screen_instances.has(state):
		return _screen_instances[state]
	var scene: PackedScene = _screen_scenes.get(state, null)
	if scene == null:
		return null
	var instance := scene.instantiate() as MenuScreen
	if instance == null:
		push_error("UIManager: сцена состояния %s не наследует MenuScreen." % str(state))
		return null
	_screen_instances[state] = instance
	return instance

func _input_block(block: bool) -> void:
	_is_blocked = block
	if input_blocker != null:
		input_blocker.visible = block
	get_tree().paused = block

func get_settings() -> SettingsData:
	return _settings

func is_input_blocked() -> bool:
	return _is_blocked

func _exit_tree() -> void:
	if _current_screen != null:
		_current_screen.on_exit()
	if _settings != null:
		_settings.save()
		_settings.apply()
