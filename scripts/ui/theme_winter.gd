class_name ThemeWinter
extends RefCounted
## ============================================================================
## THEME WINTER — единая тема меню «Зимний хоррор».
## Все цвета, размеры, тайминги — константы этого класса.
## Стиль кнопок: StyleBoxFlat, скруглённые углы, полупрозрачная заливка,
## ледяная окантовка, состояния normal/hover/pressed/focus/disabled через Tween.
## ============================================================================

# ---------------------------------------------------------------------------- ПАЛИТРА
const BG_DEEP := Color(0.039, 0.055, 0.078)      # #0a0e14 — глубокий тёмно-синий/чёрный
const ICE_LIGHT := Color(0.498, 0.722, 0.831)    # #7fb8d4 — ледяной акцент
const ICE_PALE := Color(0.659, 0.847, 0.910)     # #a8d8e8 — бледно-ледяной
const TEXT_COLD_WHITE := Color(0.910, 0.957, 0.973)  # #e8f4f8 — холодный белый
const ACCENT_RED := Color(0.780, 0.220, 0.220)   # приглушённый красный для опасных действий
const PANEL_ALPHA := 0.20

# ---------------------------------------------------------------------------- РАЗМЕРЫ КНОПОК
const BTN_RADIUS_NORMAL := 10.0
const BTN_RADIUS_HOVER := 12.0
const BTN_BORDER_WIDTH := 1.5
const BTN_BORDER_WIDTH_HOVER := 2.0
const BTN_PUSH_OFFSET := 2.0   # сдвиг контента при нажатии
const BTN_ALPHA_NORMAL := 0.20
const BTN_ALPHA_HOVER := 0.35
const BTN_ALPHA_PRESSED := 0.45
const BTN_ALPHA_DISABLED := 0.35

# ---------------------------------------------------------------------------- ТАЙМИНГИ
const BTN_TWEEN_DURATION := 0.15
const FOCUS_PULSE_DURATION := 1.5
const TITLE_BREATH_DURATION := 3.0
const MENU_ITEM_HOVER_OFFSET := 4.0

# ---------------------------------------------------------------------------- ШРИФТЫ
const TITLE_FONT_SIZE := 72.0
const MENU_ITEM_FONT_SIZE := 32.0
const SETTING_LABEL_FONT_SIZE := 20.0

## Создать StyleBoxFlat для кнопки.
## fill_color — заливка, border_color — окантовка, radius — скругление.
static func make_stylebox(
	fill_color: Color,
	border_color: Color,
	radius: float = BTN_RADIUS_NORMAL,
	border_width: float = BTN_BORDER_WIDTH
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_color
	sb.border_color = border_color
	sb.border_width_left = border_width
	sb.border_width_right = border_width
	sb.border_width_top = border_width
	sb.border_width_bottom = border_width
	sb.expand_margin_left = 0
	sb.expand_margin_right = 0
	sb.expand_margin_top = 0
	sb.expand_margin_bottom = 0
	# Скругление через corner_radius (Godot 4.3+); для совместимости 4.7 используем отдельные поля.
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	return sb

## Нормальное состояние кнопки.
static func btn_normal() -> StyleBoxFlat:
	return make_stylebox(
		Color(1.0, 1.0, 1.0, BTN_ALPHA_NORMAL),
		ICE_LIGHT,
		BTN_RADIUS_NORMAL,
		BTN_BORDER_WIDTH
	)

## Состояние наведения.
static func btn_hover() -> StyleBoxFlat:
	return make_stylebox(
		ICE_PALE,
		TEXT_COLD_WHITE,
		BTN_RADIUS_HOVER,
		BTN_BORDER_WIDTH_HOVER
	)

## Состояние нажатия.
static func btn_pressed() -> StyleBoxFlat:
	return make_stylebox(
		TEXT_COLD_WHITE,
		ICE_LIGHT,
		BTN_RADIUS_NORMAL,
		BTN_BORDER_WIDTH
	)

## Состояние фокуса.
static func btn_focus() -> StyleBoxFlat:
	return make_stylebox(
		Color(1.0, 1.0, 1.0, BTN_ALPHA_NORMAL),
		ICE_PALE,
		BTN_RADIUS_HOVER,
		BTN_BORDER_WIDTH_HOVER
	)

## Состояние отключения.
static func btn_disabled() -> StyleBoxFlat:
	return make_stylebox(
		Color(1.0, 1.0, 1.0, BTN_ALPHA_DISABLED),
		Color(0.5, 0.5, 0.5, 0.5),
		BTN_RADIUS_NORMAL,
		BTN_BORDER_WIDTH
	)

## Анимировать переход стиля кнопки через Tween (не мгновенно).
static func tween_button_style(button: Button, target_style: StyleBoxFlat, duration: float = BTN_TWEEN_DURATION) -> Tween:
	# Tween не может напрямую анимировать StyleBox, поэтому анимируем modulate.
	# create_tween() принадлежит узлу, поэтому берём его у самой кнопки.
	var tw := button.create_tween()
	tw.tween_property(button, "modulate:a", 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tw

## Стиль для фона панели (полупрозрачный тёмный).
static func panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, PANEL_ALPHA)
	sb.corner_radius_top_left = 16.0
	sb.corner_radius_top_right = 16.0
	sb.corner_radius_bottom_left = 16.0
	sb.corner_radius_bottom_right = 16.0
	return sb

## Стиль для ползунка (трек).
static func slider_track_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.15)
	sb.corner_radius_top_left = 4.0
	sb.corner_radius_top_right = 4.0
	sb.corner_radius_bottom_left = 4.0
	sb.corner_radius_bottom_right = 4.0
	return sb

## Стиль для ручки ползунка.
static func slider_grab_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ICE_LIGHT
	sb.corner_radius_top_left = 6.0
	sb.corner_radius_top_right = 6.0
	sb.corner_radius_bottom_left = 6.0
	sb.corner_radius_bottom_right = 6.0
	return sb