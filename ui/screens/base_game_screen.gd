class_name BaseGameScreen
extends CanvasLayer
## ============================================================================
## БАЗОВЫЙ КЛАСС МОДАЛЬНЫХ ЭКРАНОВ (Смерть, Победа, Пауза).
## Архитектура: Godot 4 Docs (Pausing games) + XAG 118 (Menu Navigation).
## ============================================================================

signal screen_closed

# Слой 40: выше HUD (10-30), но ниже системных оверлеев (100)
const SCREEN_LAYER := 40

var _bg: ColorRect
var _root_container: Control
var _fade_tween: Tween = null


func _ready() -> void:
	layer = SCREEN_LAYER
	# КРИТИЧНО: Экран должен работать, когда игра на паузе (get_tree().paused = true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_build_base_layout()


## Создает затемненный фон, блокирующий ввод в игровой мир.
func _build_base_layout() -> void:
	_root_container = Control.new()
	_root_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root_container)

	_bg = ColorRect.new()
	_bg.color = Color(0.02, 0.03, 0.05, 0.85) # Темный полупрозрачный фон
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# КРИТИЧНО: STOP предотвращает "просачивание" кликов мыши в игру под экраном
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_container.add_child(_bg)


## Показать экран с анимацией и установкой фокуса (XAG 118).
func show_screen() -> void:
	if visible:
		return
	visible = true
	_on_show_logic() # Переопределяется в наследниках (например, для паузы)
	_fade_in()
	# Даем движку кадр на отрисовку, затем передаем фокус для геймпада
	await get_tree().process_frame
	_grab_primary_focus()


## Скрыть экран с анимацией.
func hide_screen() -> void:
	if not visible:
		return
	_on_hide_logic() # Переопределяется в наследниках
	_fade_out()


func _fade_in() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 1.0, 0.25) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _fade_out() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 0.0, 0.25) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_fade_tween.tween_callback(func():
		visible = false
		screen_closed.emit()
	)


## Переопределяется в наследниках для установки фокуса на главную кнопку.
func _grab_primary_focus() -> void:
	pass


func _on_show_logic() -> void:
	pass


func _on_hide_logic() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_cancel_pressed()
		get_viewport().set_input_as_handled()


func _on_cancel_pressed() -> void:
	# По умолчанию: закрытие экрана. Наследники могут переопределить (напр., Пауза).
	hide_screen()
