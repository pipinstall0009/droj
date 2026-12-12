extends CanvasLayer
## ============================================================================
## UI MANAGER — фасад экранов меню в игре.
##
## Два режима, и они не должны пересекаться:
##   • главное меню (main_menu.tscn) — окна MenuOverlay живут в самой сцене и
##     сами ведут стек MenuStateMachine. UIManager в этом режиме НИЧЕГО не
##     открывает: иначе поверх окна появлялся бы дубль полноэкранной сцены;
##   • игра — экраны MenuScreen (пауза, слоты) и окно настроек открывает
##     UIManager по состояниям MenuStateMachine.
##
## Обязанности менеджера:
##   • слои: блокировщик ввода → экраны → окна (блокировщик лежит ПОД экранами,
##     иначе он съедал клики по кнопкам паузы);
##   • блокировка ввода в мир и пауза дерева, пока открыт игровой экран;
##   • сигналы экрана navigate_next / back_requested;
##   • настройки из паузы открываются тем же окном SettingsOverlay, что и в
##     главном меню, — один вид и один код на оба входа.
## ============================================================================

## Полноэкранные сцены, которые открываются только в игре.
const SCENE_PAUSE := "res://scenes/ui/pause_menu.tscn"
const SCENE_SAVES := "res://scenes/ui/save_load_menu.tscn"
## Группа главного меню: пока она в дереве, окнами владеет сама сцена.
const MAIN_MENU_GROUP := "main_menu"

var input_blocker: Control
var screen_container: Control
var overlay_layer: Control

var _screen_scenes: Dictionary = {}
var _screen_instances: Dictionary = {}
var _current_screen: MenuScreen = null
var _current_state: int = -1
var _settings_overlay: MenuOverlay = null
var _is_blocked: bool = false
## Параметры для следующего on_enter: сбрасываются после открытия экрана.
var _pending_params: Dictionary = {}

signal screen_opened(state)
signal screen_closed(state)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_build_nodes()
	_register_screen(MenuStateMachine.MenuState.PAUSED, SCENE_PAUSE)
	_register_screen(MenuStateMachine.MenuState.SAVES, SCENE_SAVES)
	MenuStateMachine.state_changed.connect(_on_menu_state_changed)
	MenuStateMachine.back_pressed.connect(_on_back_pressed)

## Слои создаются в коде: у автолоада нет своей сцены, @onready на $Node не работает.
func _build_nodes() -> void:
	# Блокировщик — первым: экраны и окна должны быть ВЫШЕ него, иначе он
	# перехватывает мышь и кнопки паузы не нажимаются.
	input_blocker = Control.new()
	input_blocker.name = "InputBlocker"
	input_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	input_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	input_blocker.visible = false
	add_child(input_blocker)

	screen_container = Control.new()
	screen_container.name = "ScreenContainer"
	screen_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_container)

	overlay_layer = Control.new()
	overlay_layer.name = "OverlayLayer"
	overlay_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay_layer)

func _register_screen(state: MenuStateMachine.MenuState, scene_path: String) -> void:
	var scene: PackedScene = load(scene_path) as PackedScene
	if scene == null:
		push_error("UIManager: не удалось загрузить сцену %s для состояния %s." % [
			scene_path, str(state),
		])
		return
	_screen_scenes[state] = scene

## Пока главное меню в дереве, меню-состояния обслуживают его окна.
func _is_main_menu_active() -> bool:
	return get_tree().get_first_node_in_group(MAIN_MENU_GROUP) != null

## Открыть состояние (экран) через MenuStateMachine.
## params доходят до MenuScreen.on_enter (например, {"mode": "save"} для слотов).
func open_state(state: MenuStateMachine.MenuState, params: Dictionary = {}) -> void:
	if _is_main_menu_active():
		return
	if state == MenuStateMachine.current_state:
		return
	_pending_params = params
	MenuStateMachine.push_state(state)

## Открыть окно-оверлей поверх экранов (настройки в паузе).
func open_overlay(overlay: MenuOverlay) -> void:
	if overlay == null:
		return
	overlay.closed.connect(_on_overlay_closed.bind(overlay))
	overlay_layer.add_child(overlay)

## Настройки в игре: то же окно, что и в главном меню, — один вид и один код.
func open_settings() -> void:
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		return
	_settings_overlay = SettingsOverlay.new()
	_settings_overlay.name = "SettingsOverlay"
	open_overlay(_settings_overlay)

## Закрыть текущее состояние (вернуть назад).
func close_current() -> void:
	if _is_main_menu_active():
		return
	MenuStateMachine.pop_state()

## Открыть паузу из игры.
func open_pause_menu() -> void:
	if _is_main_menu_active():
		return
	if MenuStateMachine.is_state(MenuStateMachine.MenuState.PAUSED):
		return
	MenuStateMachine.push_state(MenuStateMachine.MenuState.PAUSED)

## Снять паузу. Экран и блокировку снимает _on_menu_state_changed на pop.
func close_pause_menu() -> void:
	if not MenuStateMachine.is_state(MenuStateMachine.MenuState.PAUSED):
		return
	MenuStateMachine.pop_state()
	# Возвращаем игру в активное состояние: иначе GameStateManager останется
	# в PAUSE_MENU и мир не продолжит тикать.
	if GameStateManager.state == GameStateManager.GameState.PAUSE_MENU:
		GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)

func _on_menu_state_changed(_prev_state: MenuStateMachine.MenuState,
		curr_state: MenuStateMachine.MenuState) -> void:
	# Главное меню: экраны не нужны, окна уже открыла сама сцена.
	if _is_main_menu_active():
		_close_screen()
		_input_block(false)
		return

	_close_screen()
	var screen := _get_screen_instance(curr_state)
	if screen == null:
		# Состояние без полноэкранной сцены (MAIN после выхода из паузы):
		# открывать нечего, но ввод в мир разблокируем.
		_input_block(false)
		return

	_current_screen = screen
	_current_state = curr_state
	if screen.get_parent() == null:
		screen_container.add_child(screen)
	screen.on_enter(_pending_params)
	_pending_params = {}
	_input_block(true)
	screen_opened.emit(curr_state)

func _close_screen() -> void:
	if _current_screen == null or not is_instance_valid(_current_screen):
		_current_screen = null
		_current_state = -1
		return
	var state: int = _current_state
	_current_screen.on_exit()
	_current_screen = null
	_current_state = -1
	screen_closed.emit(state)

## Экземпляр экрана по состоянию. Кэшируется: пауза и слоты переживают
## многократные открытия, а сигналы подключаются один раз.
func _get_screen_instance(state: MenuStateMachine.MenuState) -> MenuScreen:
	var cached: Variant = _screen_instances.get(state)
	if cached is MenuScreen and is_instance_valid(cached):
		return cached
	_screen_instances.erase(state)

	var scene: PackedScene = _screen_scenes.get(state) as PackedScene
	if scene == null:
		# У состояния нет сцены — это нормально для MAIN/CREDITS: их окна
		# рисует главное меню, а не UIManager.
		return null
	var instance := scene.instantiate() as MenuScreen
	if instance == null:
		push_error("UIManager: сцена состояния %s не наследует MenuScreen." % str(state))
		return null
	_connect_screen(instance)
	_screen_instances[state] = instance
	return instance

## Сигналы экрана: переход на подэкран и «назад» из самого экрана.
func _connect_screen(screen: MenuScreen) -> void:
	if not screen.navigate_next.is_connected(_on_screen_navigate):
		screen.navigate_next.connect(_on_screen_navigate)
	if not screen.back_requested.is_connected(_on_screen_back):
		screen.back_requested.connect(_on_screen_back)

func _on_screen_navigate(target: String) -> void:
	match target:
		"settings":
			open_settings()
		"saves":
			open_state(MenuStateMachine.MenuState.SAVES, {"mode": "save"})
		"main_menu":
			GameFlow.open_main_menu()
		_:
			push_warning("UIManager: экран просит неизвестный переход «%s»." % target)

func _on_screen_back() -> void:
	close_current()

func _on_back_pressed() -> void:
	# В главном меню Esc обрабатывают сами окна (MenuOverlay._unhandled_input).
	if _is_main_menu_active():
		return
	if MenuStateMachine.is_state(MenuStateMachine.MenuState.PAUSED):
		close_pause_menu()
		return
	if MenuStateMachine.depth() > 1:
		close_current()

func _on_overlay_closed(overlay: MenuOverlay) -> void:
	if overlay == _settings_overlay:
		_settings_overlay = null

func _input_block(block: bool) -> void:
	_is_blocked = block
	if input_blocker != null and is_instance_valid(input_blocker):
		input_blocker.visible = block
	var tree := get_tree()
	if tree != null:
		tree.paused = block

func is_input_blocked() -> bool:
	return _is_blocked

func _exit_tree() -> void:
	_close_screen()
	# Освобождаем кэшированные экземпляры экранов: без этого каждый перезаход
	# в меню создаёт дубликаты MenuScreen, которые живут до конца сессии.
	for key in _screen_instances:
		var inst: MenuScreen = _screen_instances[key] as MenuScreen
		if inst != null and is_instance_valid(inst):
			inst.queue_free()
	_screen_instances.clear()
	if input_blocker != null and is_instance_valid(input_blocker):
		input_blocker.visible = false
	if _settings_overlay != null and is_instance_valid(_settings_overlay):
		_settings_overlay.queue_free()
		_settings_overlay = null
	var tree := get_tree()
	if tree != null:
		tree.paused = false
