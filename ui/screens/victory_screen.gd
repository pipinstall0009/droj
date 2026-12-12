class_name VictoryScreen
extends "res://ui/screens/base_game_screen.gd"
## ============================================================================
## ЭКРАН ПОБЕДЫ.
## ============================================================================

var _title: Label
var _stats: Label
var _menu_btn: Button


func _ready() -> void:
	super._ready()
	_build_ui()


func _build_ui() -> void:
	_title = Label.new()
	_title.text = "ПОБЕДА"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_top = -150
	_root_container.add_child(_title)

	_stats = Label.new()
	_stats.text = "Время: 00:00\nМонеты: 0"
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats.add_theme_font_size_override("font_size", 24)
	_stats.add_theme_color_override("font_color", Color(0.88, 0.90, 0.93))
	_stats.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stats.offset_top = 20
	_root_container.add_child(_stats)

	_menu_btn = _create_button("В ГЛАВНОЕ МЕНЮ")
	_menu_btn.pressed.connect(_on_menu)
	_menu_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_menu_btn.offset_bottom = -100
	_root_container.add_child(_menu_btn)


func _create_button(text: String) -> Button:
	var btn = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(280, 56)
	btn.focus_mode = Control.FOCUS_ALL
	return btn


func _on_show_logic() -> void:
	# Обновляем статистику в момент показа
	var mins := int(GameFlow.playtime) / 60
	var secs := int(GameFlow.playtime) % 60
	_stats.text = "Время: %02d:%02d\nМонеты: %d" % [mins, secs, GameFlow.coins]


func _grab_primary_focus() -> void:
	if is_instance_valid(_menu_btn):
		_menu_btn.grab_focus()


func _on_menu() -> void:
	EventBus.request_quit_to_menu.emit()
	hide_screen()
