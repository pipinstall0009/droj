class_name FrostCheckbox
extends Button
## ============================================================================
## FROST CHECKBOX — чекбокс в стиле зимнего хоррора.
## Рисует рамку и галочку через _draw, состояние хранит в toggle_mode.
## ============================================================================

const BOX_SIZE := 24.0
const BOX_COLOR := Color(1.0, 1.0, 1.0, 0.15)
const BORDER_COLOR := Color(0.498, 0.722, 0.831)   # ICE_LIGHT
const CHECK_COLOR := Color(0.659, 0.847, 0.910)    # ICE_PALE

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	toggle_mode = true
	toggled.connect(func(_pressed: bool) -> void: queue_redraw())

func _draw() -> void:
	var box_rect := Rect2(0.0, (size.y - BOX_SIZE) * 0.5, BOX_SIZE, BOX_SIZE)
	draw_rect(box_rect, BOX_COLOR, true)
	draw_rect(box_rect, BORDER_COLOR, false, 2.0)
	if button_pressed:
		var inset := BOX_SIZE * 0.25
		var check_rect := Rect2(
			box_rect.position + Vector2(inset, inset),
			Vector2(BOX_SIZE - inset * 2.0, BOX_SIZE - inset * 2.0)
		)
		draw_rect(check_rect, CHECK_COLOR, true)

func get_value() -> bool:
	return button_pressed

func set_value(value: bool) -> void:
	button_pressed = value
	queue_redraw()
