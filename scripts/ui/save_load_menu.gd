extends Control
## ============================================================================
## МЕНЮ СОХРАНЕНИЙ — режим загрузки: 5 слотов, клик по заполненному — игра.
## Открывается из главного меню; сохранение в слоты живёт в паузе игры.
## ============================================================================

const SLOT_BUTTONS: int = 5

var _slot_buttons: Array[Button] = []


func _ready() -> void:
	# ВАЖНО: anchors+offsets — голый set_anchors_preset корень не растягивает.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameStateManager.change_state(GameStateManager.GameState.MAIN_MENU)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()
	_refresh_slots()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.015, 0.02, 0.045)
	add_child(bg)

	var title := Label.new()
	title.text = "СОХРАНЕНИЯ"
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -400
	title.offset_right = 400
	title.offset_top = 70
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
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	for i in SLOT_BUTTONS:
		var btn := _slot_button(i)
		box.add_child(btn)
		_slot_buttons.append(btn)

	var back := _menu_button("НАЗАД")
	back.pressed.connect(GameFlow.open_main_menu)
	box.add_child(back)
	back.grab_focus()


func _slot_button(index: int) -> Button:
	var btn := _menu_button("Слот %d — пусто" % (index + 1))
	btn.pressed.connect(_on_slot_pressed.bind(index))
	return btn


## Обновляет подписи слотов: пусто / дата · время игры · сид.
func _refresh_slots() -> void:
	var slots := SaveManager.get_slot_list()
	for i in _slot_buttons.size():
		var meta: Dictionary = slots[i]
		if meta["exists"]:
			var dt := Time.get_datetime_string_from_unix_time(int(meta["timestamp_unix"]))
			_slot_buttons[i].text = "Слот %d — %s · %s · сид %d" % [
				i + 1, dt, _format_playtime(float(meta["playtime"])), int(meta["world_seed"]),
			]
			_slot_buttons[i].disabled = false
		else:
			_slot_buttons[i].text = "Слот %d — пусто" % (i + 1)
			_slot_buttons[i].disabled = true


func _on_slot_pressed(slot: int) -> void:
	GameFlow.continue_game(slot)


func _format_playtime(seconds: float) -> String:
	var minutes := int(seconds) / 60
	if minutes >= 60:
		return "%d ч %02d мин" % [minutes / 60, minutes % 60]
	return "%d мин" % minutes


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		GameFlow.open_main_menu()


func _menu_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(520, 46)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.92, 0.92, 0.88))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.4))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.85, 0.4))
	btn.add_theme_color_override("font_disabled_color", Color(0.4, 0.42, 0.48))
	return btn
