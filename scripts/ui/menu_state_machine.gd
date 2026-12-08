extends Node
## ============================================================================
## MENU STATE MACHINE — автомат состояний меню со стеком.
## Единственная точка переключения экранов: UIManager только слушает сигналы.
## Стек позволяет возвращаться назад (Escape) без знания, откуда пришли.
## ============================================================================

## Состояния меню. Новый экран = новое значение + сцена + запись в UIManager.
enum MenuState { MAIN, SETTINGS, GRAPHICS, AUDIO, CONTROLS, CREDITS, PAUSED, DEAD, SAVES }

## Имена состояний по индексу enum — без аллокации keys() на переход.
const STATE_NAMES: Array[String] = [
	"MAIN", "SETTINGS", "GRAPHICS", "AUDIO", "CONTROLS", "CREDITS", "PAUSED", "DEAD", "SAVES",
]

signal state_changed(prev_state: MenuState, curr_state: MenuState)
signal back_pressed

var _stack: Array[MenuState] = []

## Текущее состояние или MAIN, если стек пуст.
var current_state: MenuState:
	get:
		return _stack.back() if not _stack.is_empty() else MenuState.MAIN

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

## Открыть состояние поверх текущего.
func push_state(state: MenuState) -> void:
	if not _stack.is_empty() and _stack.back() == state:
		return
	var prev: MenuState = current_state
	_stack.append(state)
	state_changed.emit(prev, state)

## Вернуться к предыдущему состоянию. На корне стека возвращает MAIN.
func pop_state() -> void:
	if _stack.is_empty():
		return
	var prev: MenuState = current_state
	if _stack.size() == 1:
		# Корень стека — всегда MAIN: «назад» из единственного экрана ведёт в меню.
		if prev == MenuState.MAIN:
			return
		_stack[0] = MenuState.MAIN
	else:
		_stack.pop_back()
	state_changed.emit(prev, current_state)

## Заменить текущее состояние без роста стека (переход между подэкранами).
func transition_to(state: MenuState) -> void:
	if _stack.is_empty():
		push_state(state)
		return
	if _stack.back() == state:
		return
	var prev: MenuState = current_state
	_stack[_stack.size() - 1] = state
	state_changed.emit(prev, state)

## Сбросить стек к одному состоянию (например, при выходе в главное меню).
func reset_to(state: MenuState) -> void:
	var prev: MenuState = current_state
	_stack.clear()
	_stack.append(state)
	state_changed.emit(prev, state)

func is_state(state: MenuState) -> bool:
	return current_state == state

func depth() -> int:
	return _stack.size()

## Запрос «назад» (Escape / кнопка B геймпада).
func request_back() -> void:
	back_pressed.emit()
