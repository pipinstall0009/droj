extends MenuScreen
## ============================================================================
## PAUSE MENU — экран паузы в стиле зимнего хоррора.
## Строится кодом: фон (градиент + снегопад + виньетка), заголовок с «дыханием»,
## колонка кованых кнопок из MenuData, каскадное появление.
## Пункты: продолжить / сохранить / настройки / в главное меню.
## ============================================================================

const SNOW_SHADER_PATH := "res://shaders/snowfall.gdshader"
const TITLE_TEXT := "ПАУЗА"
const BUTTON_WIDTH := 360.0
const BUTTON_HEIGHT := 54.0
const BUTTON_GAP := 12.0

var _buttons: Array[Button] = []
var _title: Label
var _breath_tween: Tween
var _snow: ColorRect

func _ready() -> void:
	super._ready()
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

	# --- Снегопад поверх градиента.
	_snow = ColorRect.new()
	_snow.name = "Snowfall"
	_snow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SNOW_SHADER_PATH):
		var material := ShaderMaterial.new()
		material.shader = load(SNOW_SHADER_PATH)
		_snow.material = material
	add_child(_snow)

	# --- Виньетка: затемнение по краям.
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
	_title.text = TITLE_TEXT
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 56)
	_title.add_theme_color_override("font_color", ThemeWinter.TEXT_COLD_WHITE)
	_title.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	_title.add_theme_constant_override("outline_size", 8)
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.offset_left = -300.0
	_title.offset_right = 300.0
	_title.offset_top = 120.0
	add_child(_title)
	_start_title_breath()

	# --- Колонка кнопок.
	var container := VBoxContainer.new()
	container.name = "MenuContainer"
	container.set_anchors_preset(Control.PRESET_CENTER)
	container.offset_left = -BUTTON_WIDTH * 0.5
	container.offset_right = BUTTON_WIDTH * 0.5
	container.offset_top = -40.0
	container.add_theme_constant_override("separation", int(BUTTON_GAP))
	add_child(container)

	for item in MenuData.pause_items():
		var button := _make_button(item)
		container.add_child(button)
		_buttons.append(button)

func _make_button(item: Dictionary) -> Button:
	var button := Button.new()
	button.name = "Btn_%s" % str(item.get("key", "item"))
	button.text = MenuData.label_for(str(item.get("label_key", "")))
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, BUTTON_HEIGHT)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.disabled = not bool(item.get("enabled", true))
	_style_button(button, bool(item.get("danger", false)))
	button.pressed.connect(_on_item_pressed.bind(str(item.get("action", ""))))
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
	button.add_theme_font_size_override("font_size", 22)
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

func _on_item_pressed(action: String) -> void:
	match action:
		"resume":
			back_requested.emit()
		"save":
			# Экран слотов поверх паузы: режим сохранения, а не заглушка.
			UIManager.open_state(MenuStateMachine.MenuState.SAVES, {"mode": "save"})
		"open_settings":
			navigate_next.emit("settings")
		"main_menu":
			GameFlow.open_main_menu()
		_:
			push_warning("PauseMenu: неизвестное действие «%s»." % action)

func _show_toast(text: String) -> void:
	if _title == null:
		return
	_title.text = text
	_title.add_theme_font_size_override("font_size", 28)
	var timer := get_tree().create_timer(1.6, true)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(_title):
			_title.text = TITLE_TEXT
			_title.add_theme_font_size_override("font_size", 56)
	)

func on_enter(params: Dictionary = {}) -> void:
	super.on_enter(params)
	animate_cascade(_buttons, 0.08)

func _grab_initial_focus() -> void:
	if not _buttons.is_empty() and is_instance_valid(_buttons[0]):
		_buttons[0].grab_focus()

func _exit_tree() -> void:
	super._exit_tree()
	if _breath_tween != null and _breath_tween.is_valid():
		_breath_tween.kill()
