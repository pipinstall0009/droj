class_name PauseScreen
extends "res://ui/screens/base_game_screen.gd"
## ============================================================================
## ЭКРАН ПАУЗЫ. Корректная работа с `get_tree().paused`.
## ============================================================================

var _continue_btn: Button
var _settings_btn: Button
var _menu_btn: Button


func _ready() -> void:
	super._ready()
	_build_ui()


func _build_ui() -> void:
	var title = Label.new()
	title.text = "ПАУЗА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.offset_top = -150
	_root_container.add_child(title)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_root_container.add_child(vbox)

	_continue_btn = _create_button("ПРОДОЛЖИТЬ")
	_continue_btn.pressed.connect(hide_screen)
	vbox.add_child(_continue_btn)

	_settings_btn = _create_button("НАСТРОЙКИ")
	_settings_btn.pressed.connect(_on_settings)
	vbox.add_child(_settings_btn)

	_menu_btn = _create_button("В ГЛАВНОЕ МЕНЮ")
	_menu_btn.pressed.connect(_on_menu)
	vbox.add_child(_menu_btn)


func _create_button(text: String) -> Button:
	var btn = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(280, 56)
	btn.focus_mode = Control.FOCUS_ALL
	return btn


func _on_show_logic() -> void:
	# Ставим мир на паузу при открытии
	get_tree().paused = true


func _on_hide_logic() -> void:
	# Снимаем паузу при закрытии
	get_tree().paused = false


func _grab_primary_focus() -> void:
	if is_instance_valid(_continue_btn):
		_continue_btn.grab_focus()


func _on_cancel_pressed() -> void:
	# Esc на экране паузы закрывает её, а не игру
	hide_screen()


func _on_settings() -> void:
	EventBus.request_open_settings.emit()


func _on_menu() -> void:
	get_tree().paused = false # Снимаем паузу перед выходом
	EventBus.request_quit_to_menu.emit()
	hide_screen()
