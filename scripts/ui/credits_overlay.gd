class_name CreditsOverlay
extends MenuOverlay
## ============================================================================
## ОКНО ТИТРОВ — кто и на чём сделан проект.
##
## Версия движка и платформа берутся из Engine, а не пишутся руками: титры
## не разойдутся с реальностью после обновления Godot. Остальное — подпись
## авторов и описание мира.
## ============================================================================

const GAME_TITLE := "«Дрожь» — зимнее выживание"
const GAME_VERSION := "Версия 1.0.3"
const STUDIO := "Ancient Echoes Games · 2026"


func _window_title() -> String:
	return "ТИТРЫ"


func _window_subtitle() -> String:
	return STUDIO


func _build_content(box: VBoxContainer) -> void:
	_add_section(box, "ИГРА", [GAME_TITLE, GAME_VERSION])
	_add_section(box, "ДВИЖОК И ТЕХНОЛОГИИ", [
		"Godot Engine %s" % Engine.get_version_info().get("string", "4.x"),
		"GDScript",
		"Процедурная генерация мира по сиду",
		"Платформа: %s" % OS.get_name(),
	])
	_add_section(box, "МИР", [
		"Единый мир 180 × 180 метров",
		"6 зон, 3 переходных угла и периметр",
		"Зимняя ночь: снегопад, туман, зимний рельеф",
		"12 целей в едином мире, 8 в старой деревне",
	])
	_add_section(box, "БЛАГОДАРНОСТИ", [
		"Всем, кто тестировал сборки и присылал отчёты об ошибках",
	])


func _add_section(box: VBoxContainer, title: String, lines: Array) -> void:
	box.add_child(make_section(title))
	for line in lines:
		box.add_child(make_paragraph(str(line), 16, true))
