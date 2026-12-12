class_name SettingsOverlay
extends MenuOverlay
## ============================================================================
## ОКНО НАСТРОЙКИ — графика, звук и управление прямо поверх главного меню.
##
## Раньше «НАСТРОЙКИ» уводило на отдельную сцену settings_menu.tscn. Теперь
## все настройки живут в окне и применяются мгновенно через SettingsManager:
## полноэкранный режим, VSync, качество мира, три шины громкости и перебинд
## клавиш. Значения читаются из SettingsManager, а не из констант окна.
## ============================================================================

## Действия, которые можно переназначить (порядок — порядок строк).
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
const QUALITY_ORDER: Array[String] = ["low", "medium", "high"]
const QUALITY_TITLES := {
	"low": "Низкое",
	"medium": "Среднее",
	"high": "Высокое",
}

## Действие, ожидающее нажатия клавиши ("" — не ждём).
var _capturing_action: String = ""
var _key_buttons: Dictionary[String, Button] = {}
var _fullscreen_toggle: CheckButton
var _vsync_toggle: CheckButton
var _quality_option: OptionButton
var _quality_hint: Label
var _bind_hint: Label


func _window_title() -> String:
	return "НАСТРОЙКИ"


func _window_subtitle() -> String:
	return "Изменения применяются сразу и сохраняются в user://settings.cfg."


func _build_content(box: VBoxContainer) -> void:
	_key_buttons.clear()

	# --- Графика.
	box.add_child(make_section("ГРАФИКА"))
	_fullscreen_toggle = _make_toggle("Полноэкранный режим", SettingsManager.get_fullscreen())
	_fullscreen_toggle.toggled.connect(SettingsManager.set_fullscreen)
	box.add_child(_fullscreen_toggle)

	_vsync_toggle = _make_toggle("Вертикальная синхронизация", SettingsManager.get_vsync())
	_vsync_toggle.toggled.connect(SettingsManager.set_vsync)
	box.add_child(_vsync_toggle)

	var quality_row := HBoxContainer.new()
	quality_row.add_theme_constant_override("separation", 16)
	quality_row.add_child(_row_label("Качество мира"))
	_quality_option = OptionButton.new()
	_quality_option.custom_minimum_size = Vector2(220.0, 36.0)
	for i in QUALITY_ORDER.size():
		_quality_option.add_item(QUALITY_TITLES[QUALITY_ORDER[i]], i)
	_quality_option.selected = clampi(QUALITY_ORDER.find(SettingsManager.get_quality()), 0, 2)
	_quality_option.item_selected.connect(_on_quality_selected)
	quality_row.add_child(_quality_option)
	box.add_child(quality_row)

	_quality_hint = make_paragraph("", 13)
	box.add_child(_quality_hint)
	_update_quality_hint()

	box.add_child(make_divider())

	# --- Звук.
	box.add_child(make_section("ЗВУК"))
	box.add_child(_volume_row("Общая громкость", SettingsManager.BUS_MASTER,
		SettingsManager.get_volume_master()))
	box.add_child(_volume_row("Музыка", SettingsManager.BUS_MUSIC,
		SettingsManager.get_volume_music()))
	box.add_child(_volume_row("Эффекты", SettingsManager.BUS_SFX,
		SettingsManager.get_volume_sfx()))

	box.add_child(make_divider())

	# --- Управление.
	box.add_child(make_section("УПРАВЛЕНИЕ"))
	for action in ACTIONS:
		box.add_child(_keybind_row(action))

	_bind_hint = make_paragraph(
		"Нажмите на клавишу действия, чтобы переназначить. Esc — отмена.", 13)
	box.add_child(_bind_hint)

	var reset := make_button("СБРОСИТЬ НАСТРОЙКИ")
	reset.name = "Btn_Reset"
	reset.pressed.connect(_on_reset)
	box.add_child(reset)

	# --- Состояние приложения: что сейчас делает игра, по данным GameStateManager.
	box.add_child(make_divider())
	box.add_child(make_section("СОСТОЯНИЕ"))
	box.add_child(make_row("Приложение",
		GameStateManager.STATE_NAMES[GameStateManager.state], true))
	box.add_child(make_row("Экран меню",
		MenuStateMachine.STATE_NAMES[MenuStateMachine.current_state]))
	box.add_child(make_row("Файл настроек", SettingsManager.SETTINGS_PATH))


func _initial_focus() -> Control:
	return _fullscreen_toggle


func _make_toggle(text: String, pressed: bool) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.button_pressed = pressed
	toggle.add_theme_font_size_override("font_size", 17)
	toggle.add_theme_color_override("font_color", ThemeWinter.TEXT_COLD_WHITE)
	toggle.add_theme_color_override("font_hover_color", ThemeWinter.ICE_PALE)
	toggle.add_theme_color_override("font_focus_color", ThemeWinter.ICE_PALE)
	return toggle


func _row_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(240.0, 0.0)
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color(ThemeWinter.TEXT_COLD_WHITE, 0.92))
	return label


## Строка громкости: подпись, ползунок и проценты. Значение пишется сразу.
func _volume_row(title: String, bus: String, value: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(_row_label(title))

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = value
	slider.custom_minimum_size = Vector2(240.0, 24.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(56.0, 0.0)
	value_label.text = "%d%%" % int(value)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", 16)
	value_label.add_theme_color_override("font_color", Color(ThemeWinter.ICE_LIGHT, 0.9))
	row.add_child(value_label)

	slider.value_changed.connect(func(new_value: float) -> void:
		SettingsManager.set_volume(bus, new_value)
		value_label.text = "%d%%" % int(new_value)
	)
	return row


## Строка перебинда: подпись действия и кнопка с текущей клавишей.
func _keybind_row(action: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(_row_label(str(ACTION_TITLES.get(action, action))))

	var button := make_button(SettingsManager.get_key_name(action))
	button.custom_minimum_size = Vector2(220.0, 38.0)
	button.pressed.connect(_on_rebind_pressed.bind(action, button))
	row.add_child(button)
	_key_buttons[action] = button
	return row


func _on_rebind_pressed(action: String, button: Button) -> void:
	_capturing_action = action
	button.text = "Нажмите клавишу…"
	if _bind_hint != null:
		_bind_hint.text = "Новая клавиша для «%s». Esc — отмена." % str(
			ACTION_TITLES.get(action, action))


func _on_quality_selected(index: int) -> void:
	SettingsManager.set_quality(QUALITY_ORDER[clampi(index, 0, QUALITY_ORDER.size() - 1)])
	_update_quality_hint()


## Подсказка показывает реальные цифры пресета, а не общие слова.
func _update_quality_hint() -> void:
	if _quality_hint == null:
		return
	var profile: Dictionary = SettingsManager.get_quality_profile()
	_quality_hint.text = "Дальность %d м · туман по краю · снег %d частиц · тени %d м. " % [
		int(profile.get("view_distance", 0.0)),
		int(profile.get("snow", 0)),
		int(profile.get("shadow_distance", 0.0)),
	] + "Дальность и снег применятся при следующей загрузке мира."


func _on_reset() -> void:
	SettingsManager.reset_to_defaults()
	_fullscreen_toggle.button_pressed = SettingsManager.get_fullscreen()
	_vsync_toggle.button_pressed = SettingsManager.get_vsync()
	_quality_option.selected = clampi(QUALITY_ORDER.find(SettingsManager.get_quality()), 0, 2)
	for action in _key_buttons.keys():
		(_key_buttons[action] as Button).text = SettingsManager.get_key_name(str(action))
	_update_quality_hint()
	if _bind_hint != null:
		_bind_hint.text = "Настройки сброшены к умолчаниям проекта."


## Перехват клавиши для перебинда. Работает, пока окно открыто.
func _input(event: InputEvent) -> void:
	if _capturing_action.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.is_echo():
		get_viewport().set_input_as_handled()
		var keycode: int = (event as InputEventKey).physical_keycode
		var action := _capturing_action
		_capturing_action = ""
		if keycode == KEY_ESCAPE:
			if _bind_hint != null:
				_bind_hint.text = "Переназначение отменено."
			_refresh_keybind_button(action)
			return
		# Конфликт: клавиша занята другим действием — не меняем биндинг молча.
		var conflict: String = SettingsManager.find_key_conflict(action, keycode)
		if not conflict.is_empty():
			if _bind_hint != null:
				_bind_hint.text = "Клавиша %s уже занята действием «%s» — биндинг не изменён." % [
					SettingsManager.get_key_name(action), str(ACTION_TITLES.get(conflict, conflict))]
			_refresh_keybind_button(action)
			return
		SettingsManager.set_keybinding(action, keycode)
		_refresh_keybind_button(action)
		if _bind_hint != null:
			_bind_hint.text = "«%s» → %s." % [
				str(ACTION_TITLES.get(action, action)), SettingsManager.get_key_name(action)]


func _refresh_keybind_button(action: String) -> void:
	if _key_buttons.has(action):
		(_key_buttons[action] as Button).text = SettingsManager.get_key_name(action)
