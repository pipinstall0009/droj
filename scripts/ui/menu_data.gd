class_name MenuData
extends Resource
## ============================================================================
## MENU DATA — описание пунктов меню как данных, а не кода.
## Тексты берутся только по ключам локализации: прямые строки в кнопках запрещены.
## Новый пункт = запись в массиве items, ядро меню не трогается.
## ============================================================================

## Один пункт: key — идентификатор действия, label_key — ключ локализации,
## action — имя действия для UIManager, enabled — доступность, danger — красный акцент.
@export var items: Array[Dictionary] = []

## Ключи локализации по умолчанию (русский). Переопределяются через TranslationServer.
const DEFAULT_LABELS := {
	"menu.start": "НОВАЯ ИГРА",
	"menu.continue": "ПРОДОЛЖИТЬ",
	"menu.load": "ЗАГРУЗИТЬ",
	"menu.settings": "НАСТРОЙКИ",
	"menu.gallery": "ГАЛЕРЕЯ",
	"menu.credits": "ТИТРЫ",
	"menu.quit": "ВЫХОД",
	"menu.resume": "ПРОДОЛЖИТЬ",
	"menu.save": "СОХРАНИТЬ",
	"menu.main_menu": "В ГЛАВНОЕ МЕНЮ",
	"menu.back": "НАЗАД",
	"settings.graphics": "ГРАФИКА",
	"settings.audio": "ЗВУК",
	"settings.controls": "УПРАВЛЕНИЕ",
}

## Собрать пункты главного меню.
static func main_menu_items() -> Array[Dictionary]:
	return [
		{"key": "start", "label_key": "menu.start", "action": "start_game", "enabled": true, "danger": false},
		{"key": "load", "label_key": "menu.load", "action": "open_saves", "enabled": true, "danger": false},
		{"key": "settings", "label_key": "menu.settings", "action": "open_settings", "enabled": true, "danger": false},
		{"key": "gallery", "label_key": "menu.gallery", "action": "open_gallery", "enabled": true, "danger": false},
		{"key": "quit", "label_key": "menu.quit", "action": "quit", "enabled": true, "danger": true},
	]

## Собрать пункты паузы.
static func pause_items() -> Array[Dictionary]:
	return [
		{"key": "resume", "label_key": "menu.resume", "action": "resume", "enabled": true, "danger": false},
		{"key": "save", "label_key": "menu.save", "action": "save", "enabled": true, "danger": false},
		{"key": "settings", "label_key": "menu.settings", "action": "open_settings", "enabled": true, "danger": false},
		{"key": "main_menu", "label_key": "menu.main_menu", "action": "main_menu", "enabled": true, "danger": true},
	]

## Текст пункта по ключу локализации с откатом на встроенный русский.
static func label_for(label_key: String) -> String:
	var translated: String = TranslationServer.translate(label_key)
	if translated != label_key:
		return translated
	return str(DEFAULT_LABELS.get(label_key, label_key))
