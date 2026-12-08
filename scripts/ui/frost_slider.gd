class_name FrostSlider
extends Range
## ============================================================================
## FROST SLIDER — кастомный ползунок в стиле зимнего хоррора.
## НЕ стандартный Godot HSlider. Рисование через _draw, стиль из ThemeWinter.
## ============================================================================

const THICKNESS := 6.0
const GRAB_RADIUS := 10.0
const TRACK_COLOR := Color(1.0, 1.0, 1.0, 0.15)
const GRAB_COLOR := Color(0.498, 0.722, 0.831)    # ICE_LIGHT
const GRAB_HOVER_COLOR := Color(0.91, 0.957, 0.973)  # TEXT_COLD_WHITE

var _is_hovered_grab: bool = false
var _dragging: bool = false

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	set_step(0.01)
	value_changed.connect(_on_value_changed)

func _draw() -> void:
	var track_rect := Rect2(0.0, (size.y - THICKNESS) * 0.5, size.x, THICKNESS)
	draw_rect(track_rect, TRACK_COLOR, true, 3.0)

	var fill_width := _value_to_x(get_value())
	if fill_width > 0.0:
		var fill_rect := Rect2(0.0, (size.y - THICKNESS) * 0.5, fill_width, THICKNESS)
		draw_rect(fill_rect, GRAB_COLOR, true, 3.0)

	var grab_center := Vector2(fill_width, size.y * 0.5)
	var grab_color := GRAB_HOVER_COLOR if _is_hovered_grab else GRAB_COLOR
	if _is_hovered_grab:
		draw_circle(grab_center, GRAB_RADIUS + 2.0, Color(1.0, 1.0, 1.0, 0.3))
	draw_circle(grab_center, GRAB_RADIUS, grab_color)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_is_hovered_grab = true
			_set_value_from_x(event.position.x)
			accept_event()
		else:
			_dragging = false
			_is_hovered_grab = false
			queue_redraw()
	elif event is InputEventMouseMotion:
		if _dragging:
			_set_value_from_x(event.position.x)
		else:
			var grab_center := Vector2(_value_to_x(get_value()), size.y * 0.5)
			var hovered: bool = event.position.distance_to(grab_center) <= GRAB_RADIUS + 4.0
			if hovered != _is_hovered_grab:
				_is_hovered_grab = hovered
				queue_redraw()

## Позиция ручки по X для текущего значения.
func _value_to_x(value: float) -> float:
	var span: float = max_value - min_value
	if span <= 0.0:
		return 0.0
	return clampf((value - min_value) / span, 0.0, 1.0) * size.x

## Значение по позиции курсора с учётом шага и границ.
func _set_value_from_x(x: float) -> void:
	if size.x <= 0.0:
		return
	var ratio := clampf(x / size.x, 0.0, 1.0)
	value = min_value + ratio * (max_value - min_value)

func _on_value_changed(_new_value: float) -> void:
	queue_redraw()
