class_name UIConstants
extends RefCounted
## ============================================================================
## UI CONSTANTS — единый модуль констант для UI-контроллеров.
## Вынесено из ui_director.gd при декомпозиции: контроллеры не должны
## тянуть весь директор ради одной строки или отступа.
##
## Здесь только данные: тексты, размеры, отступы, цвета. Логики нет.
## ============================================================================

# --- Тексты меню паузы ---
const BTN_CONTINUE: String = "ПРОДОЛЖИТЬ"
const BTN_SAVE: String = "СОХРАНИТЬ"
const BTN_MAIN_MENU: String = "В ГЛАВНОЕ МЕНЮ"
const BTN_BACK: String = "НАЗАД"
const TITLE_SAVE_GAME: String = "СОХРАНИТЬ ИГРУ"

# --- Тексты слотов сохранения ---
const SLOT_EMPTY: String = "Слот %d — пусто"
const SLOT_FILLED: String = "Слот %d — %s · %s"

# --- Тексты тостов ---
const TOAST_SAVED: String = "Сохранено в слот %d"
const TOAST_SAVE_FAILED: String = "Не удалось сохранить"
const TOAST_SAVE_UNAVAILABLE: String = "Здесь сохранение недоступно"

# --- Геометрия меню паузы ---
const PAUSE_MENU_OFFSET_X: int = 150
const PAUSE_MENU_OFFSET_Y: int = 30
const PAUSE_SEPARATION: int = 12
const SAVE_OVERLAY_OFFSET_X: int = 250
const SAVE_OVERLAY_OFFSET_Y: int = 130
const MENU_BUTTON_SIZE: Vector2 = Vector2(320, 48)

# --- Цвета ---
const FONT_MAIN: Color = Color(0.86, 0.92, 0.96)
const FONT_ACCENT: Color = Color(1.0, 0.85, 0.4)
const FONT_ACCENT_PRESSED: Color = Color(1.0, 0.7, 0.2)
