class_name DeathScreen
extends "res://ui/screens/base_game_screen.gd"
## ============================================================================
## ЭКРАН СМЕРТИ. Контролируемый респавн без перезагрузки сцены (TLOU Best Practice).
## ============================================================================

var _title: Label
var _retry_btn: Button
var _menu_btn: Button


func _ready() -> void:
	super._ready()
	_build_ui()


func _build_ui() -> void:
	_title = Label.new()
	_title.text = "ВЫ ПАЛИ"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 56)
	_title.add_theme_color_override("font_color", Color(0.85, 0.20, 0.15))
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.offset_top = -150 # Смещение вверх от центра
	_root_container.add_child(_title)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	vbox.offset_top = 40
	_root_container.add_child(vbox)

	_retry_btn = _create_button("ЗАНОВО")
	_retry_btn.pressed.connect(_on_retry)
	vbox.add_child(_retry_btn)

	_menu_btn = _create_button("ГЛАВНОЕ МЕНЮ")
	_menu_btn.pressed.connect(_on_menu)
	vbox.add_child(_menu_btn)


func _create_button(text: String) -> Button:
	var btn = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(280, 56)
	btn.focus_mode = Control.FOCUS_ALL # Важно для геймпада
	return btn


func _grab_primary_focus() -> void:
	if is_instance_valid(_retry_btn):
		_retry_btn.grab_focus()


func _on_retry() -> void:
	EventBus.request_respawn.emit()
	hide_screen()


func _on_menu() -> void:
	EventBus.request_quit_to_menu.emit()
	hide_screen()
