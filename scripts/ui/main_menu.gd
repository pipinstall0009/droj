extends Control
## ============================================================================
## ГЛАВНОЕ МЕНЮ. Кодовая сборка в стилистике игры (как весь UI проекта).
## Состояниями владеет GameStateManager, переходами — GameFlow.
## ============================================================================

const TITLE := "ДРОЖЬ"
const SUBTITLE := "ведьмак из 90-х"


func _ready() -> void:
	# ВАЖНО: именно anchors+offsets — голый set_anchors_preset на корневом
	# Control под окном не растягивает его, и вся верстка стягивается в угол.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameStateManager.change_state(GameStateManager.GameState.MAIN_MENU)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.015, 0.02, 0.045)
	add_child(bg)

	var title := Label.new()
	title.text = TITLE
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -400
	title.offset_right = 400
	title.offset_top = 84
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 76)
	title.add_theme_color_override("font_color", Color(0.86, 0.72, 0.35))
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.03, 0.95))
	title.add_theme_constant_override("outline_size", 10)
	add_child(title)

	var subtitle := Label.new()
	subtitle.text = SUBTITLE
	subtitle.set_anchors_preset(Control.PRESET_CENTER_TOP)
	subtitle.offset_left = -400
	subtitle.offset_right = 400
	subtitle.offset_top = 172
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)
	subtitle.add_theme_color_override("font_color", Color(0.72, 0.74, 0.8))
	add_child(subtitle)

	# Центрирование контейнером: VBox растет от минимума и всегда по центру
	# экрана, на любом разрешении.
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var new_game := _menu_button("НОВАЯ ИГРА")
	new_game.pressed.connect(GameFlow.start_new_game)
	box.add_child(new_game)

	var continue_btn := _menu_button("ПРОДОЛЖИТЬ")
	continue_btn.disabled = not SaveManager.has_any_save()
	continue_btn.pressed.connect(_on_continue_pressed)
	box.add_child(continue_btn)

	var saves := _menu_button("СОХРАНЕНИЯ")
	saves.pressed.connect(_open_saves)
	box.add_child(saves)

	var settings := _menu_button("НАСТРОЙКИ")
	settings.pressed.connect(_open_settings)
	box.add_child(settings)

	var quit := _menu_button("ВЫХОД")
	quit.pressed.connect(GameFlow.quit_game)
	box.add_child(quit)

	var hint := Label.new()
	hint.text = "Запуск из сборки: run_game.bat · Зимний биом: run_game.bat --winter"
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -40
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.5, 0.53, 0.6))
	add_child(hint)

	new_game.grab_focus()


func _on_continue_pressed() -> void:
	var slot := SaveManager.most_recent_slot()
	if slot >= 0:
		GameFlow.continue_game(slot)


func _open_saves() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/save_load_menu.tscn")


func _open_settings() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/settings_menu.tscn")


func _menu_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(320, 48)
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_color", Color(0.92, 0.92, 0.88))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.4))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.7, 0.2))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.85, 0.4))
	btn.add_theme_color_override("font_disabled_color", Color(0.4, 0.42, 0.48))
	return btn
