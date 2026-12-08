class_name MenuScreen
extends Control
## ============================================================================
## MENU SCREEN — базовый класс всех экранов меню.
## Предоставляет каскадное появление/исчезновение, grab_focus и сигналы навигации.
## ============================================================================

signal navigate_next(target: String)
signal select_item(key: String)
signal back_requested

## Время анимации появления/исчезновения.
const ANIM_IN_DURATION := 0.35
const ANIM_OUT_DURATION := 0.25
const CASCADE_DELAY := 0.04  # 40 мс между пунктами

var _is_entered: bool = false
var _anim_tween: Tween = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	visible = false
	modulate.a = 0.0

## Вызывается UIManager при открытии экрана. Параметры передаются из вызывающего кода.
func on_enter(params: Dictionary = {}) -> void:
	if _is_entered:
		return
	_is_entered = true
	visible = true
	modulate.a = 0.0
	# Каскадное появление: modulate 0→1 + смещение по Y.
	_animate_appear()

## Вызывается UIManager при закрытии экрана.
func on_exit() -> void:
	if not _is_entered:
		return
	_is_entered = false
	_animate_disappear()

## Анимация появления: modulate 0→1 + сдвиг по Y на -40, TRANS_CUBIC EASE_OUT.
func _animate_appear() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = create_tween()
	_anim_tween.tween_property(self, "modulate:a", 1.0, ANIM_IN_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_property(self, "position:y", position.y, 0.35) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_anim_tween.finished.connect(func() -> void:
		_grab_initial_focus()
	)

## Анимация исчезновения: обратное, TRANS_CUBIC EASE_IN.
func _animate_disappear() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = create_tween()
	_anim_tween.tween_property(self, "modulate:a", 0.0, ANIM_OUT_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_anim_tween.finished.connect(func() -> void:
		visible = false
		_is_entered = false
	)

## Grab focus на первый interactive элемент. Переопределяется в наследниках.
func _grab_initial_focus() -> void:
	pass

## Анимация каскадного появления пунктов меню.
func animate_cascade(items: Array[Button], start_delay: float = 0.0) -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()
	_anim_tween = create_tween()
	var delay: float = start_delay
	for item in items:
		item.modulate.a = 0.0
		var orig_y: float = item.position.y
		item.position = Vector2(item.position.x, orig_y + 40.0)
		_anim_tween.tween_property(item, "modulate:a", 1.0, ANIM_IN_DURATION) \
			.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_anim_tween.tween_property(item, "position:y", orig_y, ANIM_IN_DURATION) \
			.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		delay += CASCADE_DELAY

func _exit_tree() -> void:
	if _anim_tween != null and _anim_tween.is_valid():
		_anim_tween.kill()