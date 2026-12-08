extends MenuScreen
## ============================================================================
## SAVE LOAD MENU — экран слотов сохранения в стиле зимнего меню.
## Два режима:
##   • LOAD    — открывается из главного меню: клик по заполненному слоту
##               загружает игру;
##   • SAVE    — открывается из паузы: клик по слоту пишет текущую игру.
## Режим передаётся через on_enter({"mode": "save" | "load"}).
## Стиль: градиент + снегопад + виньетка + кованые кнопки ThemeWinter.
## ============================================================================

const SNOW_SHADER_PATH := "res://shaders/snowfall.gdshader"
const TITLE_LOAD := "ЗАГРУЗИТЬ ИГРУ"
const TITLE_SAVE := "СОХРАНИТЬ ИГРУ"
const BUTTON_WIDTH := 560.0
const BUTTON_HEIGHT := 52.0
const BUTTON_GAP := 10.0

var _buttons: Array[Button] = []
var _title: Label
var _hint: Label
var _breath_tween: Tween
var _mode: String = "load"


func _ready() -> void:
	super._ready()
	# ВАЖНО: anchors+offsets — голый set_anchors_preset корень не растягивает.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	# --- Фон: градиентная подложка.
	var gradient_bg := TextureRect.new()
	gradient_bg.name = "GradientBG"
	gradient_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gradient_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gradient_bg.stretch_mode = TextureRect.STRETCH_SCALE
	gradient_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient := Gradient.new()
	gradient.set_color(0, ThemeWinter.BG_DEEP)
	gradient.set_color(1, Color(0.02, 0.03, 0.05))
	var gradient_tex := GradientTexture2D.new()
	gradient_tex.gradient = gradient
	gradient_tex.fill_from = Vector2(0.0, 0.0)
	gradient_tex.fill_to = Vector2(0.0, 1.0)
	gradient_tex.width = 64
	gradient_tex.height = 64
	gradient_bg.texture = gradient_tex
	add_child(gradient_bg)

	# --- Снегопад.
	var snow := ColorRect.new()
	snow.name = "Snowfall"
	snow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SNOW_SHADER_PATH):
		var material := ShaderMaterial.new()
		material.shader = load(SNOW_SHADER_PATH)
		snow.material = material
	add_child(snow)

	# --- Виньетка.
	var vignette := TextureRect.new()
	vignette.name = "Vignette"
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vgrad := Gradient.new()
	vgrad.set_color(0, Color(0.0, 0.0, 0.0, 0.0))
	vgrad.set_color(1, Color(0.0, 0.0, 0.02, 0.85))
	var vtex := GradientTexture2D.new()
	vtex.gradient = vgrad
	vtex.fill = GradientTexture2D.FILL_RADIAL
	vtex.fill_from = Vector2(0.5, 0.5)
	vtex.fill_to = Vector2(1.0, 1.0)
	vtex.width = 128
	vtex.height = 128
	vignette.texture = vtex
	add_child(vignette)

	# --- Заголовок с «морозным дыханием».
	_title = Label.new()
	_title.name = "TitleLabel"
	_title.text = TITLE_LOAD
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 48)
	_title.add_theme_color_override("font_color", ThemeWinter.TEXT_COLD_WHITE)
	_title.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	_title.add_theme_constant_override("outline_size", 8)
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.offset_left = -400.0
	_title.offset_right = 400.0
	_title.offset_top = 90.0
	add_child(_title)
	_start_title_breath()

	# --- Колонка слотов.
	var container := VBoxContainer.new()
	container.name = "MenuContainer"
	container.set_anchors_preset(Control.PRESET_CENTER)
	container.offset_left = -BUTTON_WIDTH * 0.5
	container.offset_right = BUTTON_WIDTH * 0.5
	container.offset_top = -60.0
	container.add_theme_constant_override("separation", int(BUTTON_GAP))
	add_child(container)

	for i in SaveManager.MAX_SLOTS:
		var button := _make_button("Слот %d" % (i + 1), false)
		button.name = "Btn_Slot%d" % (i + 1)
		button.pressed.connect(_on_slot_pressed.bind(i))
		container.add_child(button)
		_buttons.append(button)

	var back := _make_button(MenuData.label_for("menu.back"), false)
	back.name = "Btn_Back"
	back.pressed.connect(func() -> void: back_requested.emit())
	container.add_child(back)
	_buttons.append(back)

	# --- Подсказка внизу: что произойдёт при выборе слота.
	_hint = Label.new()
	_hint.name = "HintLabel"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(ThemeWinter.ICE_LIGHT, 0.75))
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -400.0
	_hint.offset_right = 400.0
	_hint.offset_top = -70.0
	add_child(_hint)


func _make_button(text: String, danger: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, BUTTON_HEIGHT)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(button, danger)
	return button


## Стиль кнопки: полупрозрачная заливка, ледяная окантовка, красный акцент для опасных.
func _style_button(button: Button, danger: bool) -> void:
	var border: Color = ThemeWinter.ACCENT_RED if danger else ThemeWinter.ICE_LIGHT
	var border_hover: Color = ThemeWinter.ACCENT_RED.lightened(0.25) if danger else ThemeWinter.ICE_PALE
	button.add_theme_stylebox_override("normal", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, ThemeWinter.BTN_ALPHA_NORMAL), border))
	button.add_theme_stylebox_override("hover", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, ThemeWinter.BTN_ALPHA_HOVER), border_hover,
		ThemeWinter.BTN_RADIUS_HOVER, ThemeWinter.BTN_BORDER_WIDTH_HOVER))
	button.add_theme_stylebox_override("pressed", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, ThemeWinter.BTN_ALPHA_PRESSED), border))
	button.add_theme_stylebox_override("focus", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, ThemeWinter.BTN_ALPHA_NORMAL), border_hover,
		ThemeWinter.BTN_RADIUS_HOVER, ThemeWinter.BTN_BORDER_WIDTH_HOVER))
	button.add_theme_stylebox_override("disabled", ThemeWinter.btn_disabled())
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", ThemeWinter.TEXT_COLD_WHITE)
	button.add_theme_color_override("font_hover_color", ThemeWinter.ICE_PALE)
	button.add_theme_color_override("font_focus_color", ThemeWinter.ICE_PALE)
	button.add_theme_color_override("font_pressed_color", ThemeWinter.ICE_LIGHT)
	button.add_theme_color_override("font_disabled_color", Color(1.0, 1.0, 1.0, 0.35))


## «Морозное дыхание» заголовка: медленная пульсация прозрачности.
func _start_title_breath() -> void:
	if _breath_tween != null and _breath_tween.is_valid():
		_breath_tween.kill()
	_breath_tween = create_tween().set_loops()
	_breath_tween.tween_property(_title, "modulate:a", 0.82, ThemeWinter.TITLE_BREATH_DURATION * 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_breath_tween.tween_property(_title, "modulate:a", 1.0, ThemeWinter.TITLE_BREATH_DURATION * 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Подписи слотов: пусто / дата · время игры · прогресс зачистки.
func _refresh_slots() -> void:
	var slots := SaveManager.get_slot_list()
	for i in SaveManager.MAX_SLOTS:
		if i >= _buttons.size():
			break
		var meta: Dictionary = slots[i]
		var button: Button = _buttons[i]
		if meta["exists"]:
			var dt := Time.get_datetime_string_from_unix_time(int(meta["timestamp_unix"]))
			button.text = "Слот %d — %s · %s · %s" % [
				i + 1, dt, _format_playtime(float(meta["playtime"])),
				_format_progress(int(meta["cleared_targets"]), int(meta["total_targets"])),
			]
			button.disabled = false
		else:
			button.text = "Слот %d — пусто" % (i + 1)
			# В режиме загрузки пустой слот выбрать нельзя; в режиме сохранения — можно.
			button.disabled = _mode == "load"


func _format_playtime(seconds: float) -> String:
	var minutes := floori(seconds / 60.0)
	if minutes >= 60:
		return "%d ч %02d мин" % [floori(float(minutes) / 60.0), minutes % 60]
	return "%d мин" % minutes


func _format_progress(cleared: int, total: int) -> String:
	if total <= 0:
		return "прогресс —"
	return "зачищено %d/%d" % [cleared, total]


func _on_slot_pressed(slot: int) -> void:
	if _mode == "save":
		_save_to_slot(slot)
	else:
		_load_from_slot(slot)


func _save_to_slot(slot: int) -> void:
	if GameFlow.save_current(slot):
		_refresh_slots()
		_show_hint("Сохранено в слот %d" % (slot + 1))
	else:
		_show_hint("Сохранить не удалось: нет активной игры")


func _load_from_slot(slot: int) -> void:
	if not GameFlow.continue_game(slot):
		_show_hint("Слот %d повреждён или пуст" % (slot + 1))


func _show_hint(text: String) -> void:
	if _hint == null:
		return
	_hint.text = text
	_hint.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(2.0)
	tween.tween_property(_hint, "modulate:a", 0.0, 0.5)


func on_enter(params: Dictionary = {}) -> void:
	_mode = str(params.get("mode", "load"))
	_title.text = TITLE_SAVE if _mode == "save" else TITLE_LOAD
	_hint.text = "Выберите слот, чтобы сохранить" if _mode == "save" else "Выберите сохранение"
	_refresh_slots()
	super.on_enter(params)
	animate_cascade(_buttons, 0.05)


func _grab_initial_focus() -> void:
	for button in _buttons:
		if is_instance_valid(button) and not button.disabled:
			button.grab_focus()
			return


func _exit_tree() -> void:
	super._exit_tree()
	if _breath_tween != null and _breath_tween.is_valid():
		_breath_tween.kill()
