extends Control
## ============================================================================
## МЕНЮ НАСТРОЙКИ: окно (полный экран), вертикальная синхронизация, громкость
## (Master/Music/SFX) и перебинд клавиш. Хранение — SettingsManager
## (user://settings.cfg), применение — мгновенное.
## ============================================================================

const ACTIONS: Array[String] = [
	"move_up", "move_down", "move_left", "move_right", "attack", "dash", "restart",
]
const ACTION_TITLES := {
	"move_up": "Вперёд",
	"move_down": "Назад",
	"move_left": "Влево",
	"move_right": "Вправо",
	"attack": "Атака",
	"dash": "Рывок",
	"restart": "Перезапуск",
}
## Порядок пресетов качества для выпадающего списка.
const QUALITY_ORDER: Array[String] = ["low", "medium", "high"]

var _capturing_action: String = ""
var _key_buttons: Dictionary[String, Button] = {}
var _fullscreen_toggle: CheckButton
var _vsync_toggle: CheckButton
var _quality_option: OptionButton


func _ready() -> void:
	# ВАЖНО: anchors+offsets — голый set_anchors_preset корень не растягивает.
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
	title.text = "НАСТРОЙКИ"
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -400
	title.offset_right = 400
	title.offset_top = 56
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color(0.86, 0.72, 0.35))
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.03, 0.95))
	title.add_theme_constant_override("outline_size", 8)
	add_child(title)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	# --- Графика.
	box.add_child(_section_label("ГРАФИКА"))
	_fullscreen_toggle = CheckButton.new()
	_fullscreen_toggle.text = "Полноэкранный режим"
	_fullscreen_toggle.button_pressed = SettingsManager.get_fullscreen()
	_fullscreen_toggle.toggled.connect(SettingsManager.set_fullscreen)
	box.add_child(_fullscreen_toggle)

	_vsync_toggle = CheckButton.new()
	_vsync_toggle.text = "Вертикальная синхронизация"
	_vsync_toggle.button_pressed = SettingsManager.get_vsync()
	_vsync_toggle.toggled.connect(SettingsManager.set_vsync)
	box.add_child(_vsync_toggle)

	# Качество мира: дальность/туман/снег/тени — читаются сценой при загрузке.
	var quality_row := HBoxContainer.new()
	quality_row.add_theme_constant_override("separation", 16)
	quality_row.add_child(_row_label("Качество мира"))
	_quality_option = OptionButton.new()
	_quality_option.custom_minimum_size = Vector2(200, 36)
	_quality_option.add_item("Низкое", 0)
	_quality_option.add_item("Среднее", 1)
	_quality_option.add_item("Высокое", 2)
	_quality_option.selected = clampi(QUALITY_ORDER.find(SettingsManager.get_quality()), 0, 2)
	_quality_option.item_selected.connect(_on_quality_selected)
	quality_row.add_child(_quality_option)
	box.add_child(quality_row)

	var quality_hint := Label.new()
	quality_hint.text = "Дальность, туман и снег применятся при следующей загрузке мира"
	quality_hint.add_theme_font_size_override("font_size", 14)
	quality_hint.add_theme_color_override("font_color", Color(0.55, 0.58, 0.65))
	box.add_child(quality_hint)

	# --- Звук.
	box.add_child(_section_label("ЗВУК"))
	box.add_child(_volume_row("Общая громкость", SettingsManager.BUS_MASTER, SettingsManager.get_volume_master()))
	box.add_child(_volume_row("Музыка", SettingsManager.BUS_MUSIC, SettingsManager.get_volume_music()))
	box.add_child(_volume_row("Эффекты", SettingsManager.BUS_SFX, SettingsManager.get_volume_sfx()))

	# --- Управление.
	box.add_child(_section_label("УПРАВЛЕНИЕ"))
	for action in ACTIONS:
		box.add_child(_keybind_row(action))

	# --- Кнопки.
	var reset := _menu_button("СБРОСИТЬ НАСТРОЙКИ")
	reset.pressed.connect(_on_reset)
	box.add_child(reset)

	var back := _menu_button("НАЗАД")
	back.pressed.connect(GameFlow.open_main_menu)
	box.add_child(back)
	back.grab_focus()


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(0.72, 0.74, 0.8))
	return label


func _row_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(240, 0)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.92, 0.92, 0.88))
	return label


func _volume_row(title: String, bus: String, value: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := _row_label(title)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = value
	slider.custom_minimum_size = Vector2(240, 24)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(56, 0)
	value_label.text = "%d%%" % int(value)
	value_label.add_theme_font_size_override("font_size", 16)
	slider.value_changed.connect(func(new_value: float) -> void:
		SettingsManager.set_volume(bus, new_value)
		value_label.text = "%d%%" % int(new_value)
	)
	row.add_child(slider)
	row.add_child(value_label)
	return row


func _keybind_row(action: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(_row_label(str(ACTION_TITLES.get(action, action))))
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(200, 36)
	btn.add_theme_font_size_override("font_size", 16)
	btn.text = SettingsManager.get_key_name(action)
	btn.pressed.connect(_on_rebind_pressed.bind(action, btn))
	row.add_child(btn)
	_key_buttons[action] = btn
	return row


func _on_rebind_pressed(action: String, btn: Button) -> void:
	_capturing_action = action
	btn.text = "Нажмите клавишу…"


func _refresh_keybinds() -> void:
	for action in _key_buttons.keys():
		(_key_buttons[action] as Button).text = SettingsManager.get_key_name(str(action))


func _on_reset() -> void:
	SettingsManager.reset_to_defaults()
	_fullscreen_toggle.button_pressed = SettingsManager.get_fullscreen()
	_vsync_toggle.button_pressed = SettingsManager.get_vsync()
	_quality_option.selected = clampi(QUALITY_ORDER.find(SettingsManager.get_quality()), 0, 2)
	for action in _key_buttons.keys():
		(_key_buttons[action] as Button).text = SettingsManager.get_key_name(str(action))


func _input(event: InputEvent) -> void:
	if _capturing_action.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.is_echo():
		get_viewport().set_input_as_handled()
		var keycode: int = (event as InputEventKey).physical_keycode
		var action := _capturing_action
		_capturing_action = ""
		if keycode != KEY_ESCAPE:
			SettingsManager.set_keybinding(action, keycode)
		_refresh_keybinds()


func _on_quality_selected(index: int) -> void:
	SettingsManager.set_quality(QUALITY_ORDER[clampi(index, 0, QUALITY_ORDER.size() - 1)])


func _menu_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(600, 44)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.92, 0.92, 0.88))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.4))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.85, 0.4))
	return btn
