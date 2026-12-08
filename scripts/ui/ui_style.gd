class_name UIStyle
extends RefCounted
## ============================================================================
## UI STYLE — общий визуальный язык UI «Дрожи»: палитра паузы/конца игры,
## серифный шрифт, кованые плашки кнопок и типографика подписей.
##
## Вынесено из ui_director_controller.gd при декомпозиции: меню паузы, экран
## конца игры и HUD рисуют ОДНИМИ методами, поэтому стиль не может разъехаться.
## Здесь только данные и статические фабрики — логики нет.
## ============================================================================

# --- Палитра паузы: та же, что у главного меню (лёд, сталь, золото) ---
const PAUSE_STEEL := Color(0.10, 0.13, 0.18, 0.95)
const PAUSE_STEEL_HOVER := Color(0.16, 0.22, 0.30, 0.97)
const PAUSE_EDGE := Color(0.55, 0.72, 0.90, 0.55)
const PAUSE_EDGE_HOVER := Color(0.80, 0.68, 0.42, 0.9)
const PAUSE_ICE := Color(0.86, 0.96, 1.0)
const PAUSE_PLATE := Color(0.07, 0.10, 0.15, 0.92)
const PAUSE_SERIF: Array[String] = ["Georgia", "Palatino Linotype", "Times New Roman"]

# --- Цвета текста HUD ---
const FONT_MAIN := Color(0.92, 0.92, 0.88)
const FONT_DIM := Color(0.72, 0.74, 0.8)
const FONT_ACCENT := Color(1.0, 0.85, 0.4)
const FONT_WARM := Color(0.79, 0.71, 0.55)


## Серифный шрифт паузы — тот же набор, что у меню (системные, без ассетов).
static func serif_font() -> Font:
	var font := SystemFont.new()
	font.font_names = PAUSE_SERIF
	return font


## Кованая плашка кнопки: сталь + ледяная кромка, на наведении — золото.
static func button_box(fill: Color, edge: Color, edge_width: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(int(edge_width))
	box.set_corner_radius_all(3)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 10.0
	box.content_margin_bottom = 10.0
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 6
	return box


## Кнопка меню/паузы/конца игры в едином стиле.
static func menu_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(320, 48)
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_font_override("font", serif_font())
	btn.add_theme_color_override("font_color", FONT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.5))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.72, 0.22))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.88, 0.5))
	btn.add_theme_stylebox_override("normal", button_box(PAUSE_STEEL, PAUSE_EDGE, 1.0))
	btn.add_theme_stylebox_override("hover", button_box(PAUSE_STEEL_HOVER, PAUSE_EDGE_HOVER, 2.0))
	btn.add_theme_stylebox_override("pressed", button_box(PAUSE_STEEL_HOVER.darkened(0.15), PAUSE_EDGE_HOVER, 2.0))
	btn.add_theme_stylebox_override("focus", button_box(Color(0, 0, 0, 0), PAUSE_EDGE_HOVER, 1.0))
	return btn


## Плашка-подложка (пауза, конец игры): сталь + ледяная кромка + тень.
static func plate_box(content_margin: float = 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PAUSE_PLATE
	box.border_color = PAUSE_EDGE
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.shadow_color = Color(0, 0, 0, 0.55)
	box.shadow_size = 10
	if content_margin > 0.0:
		box.content_margin_left = content_margin
		box.content_margin_right = content_margin
		box.content_margin_top = content_margin * 0.5
		box.content_margin_bottom = content_margin * 0.42
	return box


## Типографика HUD: размер, цвет, обводка и тень подписи.
static func style_label(label: Label, size: int, color: Color, outline: int = 2) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.03, 0.95))
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 3)
