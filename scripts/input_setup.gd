class_name InputSetup
extends Node
## Эргономичная коммерческая раскладка управления (The Witcher 90 Human-Centric Controls).
## Автоматическая настройка InputMap при первом запуске — даже если project.godot
## был очищен или перенесён на другой движок.
##
## Жёсткое разделение рук:
##  • БОЕВАЯ рука (правая): атака — строго ЛКМ;
##  • МАНЕВРЕННАЯ рука (левая): рывок — Space (Пробел) + дубль на ПКМ.
## Камера полностью автономна (AdvancedCamera3D) — действия camera_rotate/camera_key
## удалены, левая рука разгружена.

const _KEYBOARD_ACTIONS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
}


static func _add_key_action(action: StringName, keys: Array, ctrl: bool = false) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		ev.ctrl_pressed = ctrl
		InputMap.action_add_event(action, ev)


static func _add_mouse_action(action: StringName, buttons: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for btn in buttons:
		var ev := InputEventMouseButton.new()
		ev.button_index = btn
		InputMap.action_add_event(action, ev)


## Вызывается один раз из world.gd в _ready().
static func ensure_actions() -> void:
	for action in _KEYBOARD_ACTIONS:
		_add_key_action(action, _KEYBOARD_ACTIONS[action])

	# БОЕВАЯ РУКА (Правая): атака жёстко на левую кнопку мыши.
	_add_mouse_action(&"attack", [MOUSE_BUTTON_LEFT])

	# МАНЕВРЕННАЯ РУКА (Левая): рывок на Space (Пробел) + дубль на ПКМ.
	_add_key_action(&"dash", [KEY_SPACE])
	_add_mouse_action(&"dash", [MOUSE_BUTTON_RIGHT])

	# Системная клавиша перезапуска сцены (Ctrl + R).
	_add_key_action(&"restart", [KEY_R], true)

	# Взаимодействие (обыск трупов и т.п.) — задел на будущее.
	_add_key_action(&"interact", [KEY_E])