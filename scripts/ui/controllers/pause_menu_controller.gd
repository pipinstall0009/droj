class_name PauseMenuController
extends SafeNode
## ============================================================================
## PAUSE MENU CONTROLLER — извлечён из ui_director.gd.
## Меню паузы и выбор слота сохранения (спецификация GameFlow).
## Наследуется от SafeNode: все safe_connect() автоматически отписываются
## при удалении из дерева (_exit_tree).
## Все константы берутся из модуля UIConstants.
## ============================================================================

var pause_menu_box: VBoxContainer
var save_overlay_box: VBoxContainer
var save_slot_buttons: Array[Button] = []

var _save_overlay_open := false
# Callback для показа контекстных подсказок (реализуется в UIDirector).
var show_hint: Callable = Callable()
# Callback для продолжения игры (реализуется в UIDirector).
var on_continue: Callable = Callable()

func _init(menu_box: VBoxContainer = null) -> void:
	if menu_box != null:
		pause_menu_box = menu_box

func set_show_hint_callback(callback: Callable) -> void:
	show_hint = callback

func set_continue_callback(callback: Callable) -> void:
	on_continue = callback

## Создаёт полное меню паузы с кнопками: продолжить / сохранить / в меню.
func build_pause_menu(root: Control) -> void:
	pause_menu_box = VBoxContainer.new()
	pause_menu_box.set_anchors_preset(Control.PRESET_CENTER)
	pause_menu_box.offset_left = -UIConstants.PAUSE_MENU_OFFSET_X
	pause_menu_box.offset_right = UIConstants.PAUSE_MENU_OFFSET_X
	pause_menu_box.offset_top = UIConstants.PAUSE_MENU_OFFSET_Y
	pause_menu_box.add_theme_constant_override("separation", UIConstants.PAUSE_SEPARATION)
	pause_menu_box.visible = false
	root.add_child(pause_menu_box)

	var continue_btn := _make_menu_button(UIConstants.BTN_CONTINUE)
	continue_btn.pressed.connect(func():
		if on_continue != null and on_continue.is_valid():
			on_continue.call()
	)
	pause_menu_box.add_child(continue_btn)

	var save_btn := _make_menu_button(UIConstants.TITLE_SAVE_GAME)
	save_btn.pressed.connect(func(): toggle_save_overlay())
	pause_menu_box.add_child(save_btn)

	var menu_btn := _make_menu_button(UIConstants.BTN_MAIN_MENU)
	menu_btn.pressed.connect(GameFlow.open_main_menu)
	pause_menu_box.add_child(menu_btn)

func build_save_overlay(root: Control) -> void:
	save_overlay_box = VBoxContainer.new()
	save_overlay_box.set_anchors_preset(Control.PRESET_CENTER)
	save_overlay_box.offset_left = -UIConstants.SAVE_OVERLAY_OFFSET_X
	save_overlay_box.offset_right = UIConstants.SAVE_OVERLAY_OFFSET_X
	save_overlay_box.offset_top = -UIConstants.SAVE_OVERLAY_OFFSET_Y
	save_overlay_box.add_theme_constant_override("separation", 10)
	save_overlay_box.visible = false
	root.add_child(save_overlay_box)

	var title := Label.new()
	title.text = UIConstants.TITLE_SAVE_GAME
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	save_overlay_box.add_child(title)

	for i in SaveManager.MAX_SLOTS:
		var slot_btn := _make_menu_button(UIConstants.SLOT_EMPTY % (i + 1))
		slot_btn.pressed.connect(_on_save_slot_pressed.bind(i))
		save_overlay_box.add_child(slot_btn)
		save_slot_buttons.append(slot_btn)

	var back := _make_menu_button(UIConstants.BTN_BACK)
	back.pressed.connect(func(): toggle_save_overlay())
	save_overlay_box.add_child(back)

func toggle_save_overlay() -> void:
	_save_overlay_open = not _save_overlay_open
	save_overlay_box.visible = _save_overlay_open
	pause_menu_box.visible = not _save_overlay_open
	if _save_overlay_open:
		refresh_save_slots()

func refresh_save_slots() -> void:
	var slots := SaveManager.get_slot_list()
	for i in save_slot_buttons.size():
		var meta: Dictionary = slots[i]
		if meta["exists"]:
			var dt := Time.get_datetime_string_from_unix_time(int(meta["timestamp_unix"]))
			save_slot_buttons[i].text = UIConstants.SLOT_FILLED % [
				i + 1, dt, _format_playtime(float(meta["playtime"])),
			]
		else:
			save_slot_buttons[i].text = UIConstants.SLOT_EMPTY % (i + 1)

func _on_save_slot_pressed(slot: int) -> void:
	var world := get_tree().current_scene
	if world == null or not world.has_method("get_save_data"):
		if show_hint != null and show_hint.is_valid():
			show_hint.call(UIConstants.TOAST_SAVE_UNAVAILABLE, 2.0)
		return
	if SaveManager.save_slot(slot, world.call("get_save_data")):
		if show_hint != null and show_hint.is_valid():
			show_hint.call(UIConstants.TOAST_SAVED % (slot + 1), 2.5)
		refresh_save_slots()
	else:
		if show_hint != null and show_hint.is_valid():
			show_hint.call(UIConstants.TOAST_SAVE_FAILED, 2.0)

func _format_playtime(seconds: float) -> String:
	var minutes := floori(seconds / 60.0)
	if minutes >= 60:
		return "%d ч %02d мин" % [floori(float(minutes) / 60.0), minutes % 60]
	return "%d мин" % minutes

func is_overlay_open() -> bool:
	return _save_overlay_open

## Показывает/скрывает основное меню паузы (кроме оверлея сохранений).
func set_pause_menu_visible(visible: bool) -> void:
	if pause_menu_box == null:
		return
	pause_menu_box.visible = visible
	if not visible:
		_save_overlay_open = false
		if save_overlay_box != null:
			save_overlay_box.visible = false

func _exit_tree() -> void:
	super._exit_tree()

## Вспомогательный метод для создания стилизованной кнопки меню.
func _make_menu_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = UIConstants.MENU_BUTTON_SIZE
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_color", UIConstants.FONT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.4))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.7, 0.2))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.85, 0.4))
	return btn