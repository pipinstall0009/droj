class_name MenuOverlay
extends Control
## ============================================================================
## MENU OVERLAY — базовое окно поверх главного меню.
## Одно окно = один компонент меню (локации, сохранения, настройки, галерея,
## статистика, титры, подтверждение выхода). Окно не меняет сцену: главное
## меню остаётся на месте, поверх него ложится затемнение и кованая плашка.
##
## Наследник переопределяет _build_content(box) и добавляет свои строки в
## колонку. Кнопка «НАЗАД», закрытие по Esc и анимация — здесь.
##
## Окно само держит фокус: Tab и стрелки ходят только по его кнопкам, а
## закрытие возвращает фокус в меню (сигнал closed).
## ============================================================================

signal closed

const PANEL_WIDTH := 760.0
const PANEL_MAX_HEIGHT := 640.0
const BUTTON_HEIGHT := 46.0
## Отступы плашки: заголовок и содержимое не липнут к рамке.
const PAD_H := 34
const PAD_V := 26

var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _content: VBoxContainer
var _scroll: ScrollContainer
var _back_button: Button
var _dim: ColorRect
var _appear_tween: Tween = null
var _closing: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_frame()
	_build_content(_content)
	_fit_scroll_height.call_deferred()
	get_viewport().size_changed.connect(_fit_scroll_height)
	_animate_in()


## Заголовок окна. Наследник может переопределить до вызова super._ready().
func _window_title() -> String:
	return "ОКНО"


## Подзаголовок под заголовком (одна строка пояснения).
func _window_subtitle() -> String:
	return ""


## Содержимое окна. Переопределяется наследником.
func _build_content(_box: VBoxContainer) -> void:
	pass


## Кнопка, которая получает фокус при открытии. По умолчанию — «НАЗАД».
func _initial_focus() -> Control:
	return _back_button


## Пересобрать содержимое на месте (например, после удаления сохранения).
## Список кнопок для фокуса собирается заново.
func rebuild_content() -> void:
	if _content == null:
		return
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_build_content(_content)
	_fit_scroll_height.call_deferred()


## Высота области прокрутки: по высоте содержимого, но не выше предела панели
## и высоты экрана. Без этого ScrollContainer с нулевым минимумом схлопывается
## в VBoxContainer, и в окне остаются только заголовок, подзаголовок и «НАЗАД».
func _fit_scroll_height() -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	if _content == null or not is_instance_valid(_content):
		return
	# Предел: PANEL_MAX_HEIGHT и высота экрана за вычетом заголовка, подзаголовка,
	# разделителя, кнопки «НАЗАД» и отступов панели.
	var view_height: float = get_viewport_rect().size.y
	var chrome: float = 190.0
	var limit: float = maxf(minf(PANEL_MAX_HEIGHT, view_height - chrome), 160.0)
	var content_height: float = _content.get_combined_minimum_size().y
	if content_height <= 0.0:
		# Минимум ещё не пересчитан (первый кадр окна) — берём предел панели.
		content_height = limit
	_scroll.custom_minimum_size = Vector2(0.0, minf(content_height, limit))


## Дата слота в человеческом виде: «08.12.2026 · 12:27».
## Time.get_datetime_string_from_unix_time отдаёт ISO-строку с «T», которая
## в кнопке слота читается как машинный код.
static func format_datetime(stamp_unix: int) -> String:
	if stamp_unix <= 0:
		return "—"
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(stamp_unix)
	return "%02d.%02d.%d · %02d:%02d" % [
		int(dt.get("day", 0)), int(dt.get("month", 0)), int(dt.get("year", 0)),
		int(dt.get("hour", 0)), int(dt.get("minute", 0)),
	]


## Длительность в «1 ч 05 мин» / «12 мин» / «45 с».
static func format_playtime(seconds: float) -> String:
	var total: int = maxi(int(seconds), 0)
	if total < 60:
		return "%d с" % total
	var minutes: int = total / 60
	if minutes >= 60:
		return "%d ч %02d мин" % [minutes / 60, minutes % 60]
	return "%d мин" % minutes


func _build_frame() -> void:
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.01, 0.02, 0.04, 0.8)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", PAD_H)
	margin.add_theme_constant_override("margin_right", PAD_H)
	margin.add_theme_constant_override("margin_top", PAD_V)
	margin.add_theme_constant_override("margin_bottom", PAD_V)
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	_title = Label.new()
	_title.name = "Title"
	_title.text = _window_title()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 32)
	_title.add_theme_color_override("font_color", ThemeWinter.TEXT_COLD_WHITE)
	_title.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	_title.add_theme_constant_override("outline_size", 6)
	column.add_child(_title)

	var subtitle_text := _window_subtitle()
	if subtitle_text != "":
		_subtitle = Label.new()
		_subtitle.name = "Subtitle"
		_subtitle.text = subtitle_text
		_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_subtitle.add_theme_font_size_override("font_size", 15)
		_subtitle.add_theme_color_override("font_color", Color(ThemeWinter.ICE_LIGHT, 0.85))
		column.add_child(_subtitle)

	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.color = Color(ThemeWinter.ICE_LIGHT, 0.35)
	column.add_child(rule)

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.custom_minimum_size = Vector2(0.0, 0.0)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)

	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content)

	_back_button = make_button("НАЗАД", false)
	_back_button.name = "Btn_Back"
	_back_button.pressed.connect(close)
	column.add_child(_back_button)


## Кованая кнопка в стиле зимнего меню. danger — красный акцент.
func make_button(text: String, danger: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0.0, BUTTON_HEIGHT)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	style_button(button, danger)
	return button


## Перекрасить кнопку: normal/hover/pressed/focus. Вызывается и на лету,
## когда строка меняет состояние (выбрана / недоступна).
func style_button(button: Button, danger: bool = false, highlighted: bool = false) -> void:
	var border: Color = ThemeWinter.ACCENT_RED if danger else ThemeWinter.ICE_LIGHT
	var border_hover: Color = ThemeWinter.ACCENT_RED.lightened(0.25) if danger else ThemeWinter.ICE_PALE
	var normal_alpha: float = ThemeWinter.BTN_ALPHA_HOVER if highlighted else ThemeWinter.BTN_ALPHA_NORMAL
	button.add_theme_stylebox_override("normal", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, normal_alpha), border_hover if highlighted else border))
	button.add_theme_stylebox_override("hover", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, ThemeWinter.BTN_ALPHA_HOVER), border_hover,
		ThemeWinter.BTN_RADIUS_HOVER, ThemeWinter.BTN_BORDER_WIDTH_HOVER))
	button.add_theme_stylebox_override("pressed", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, ThemeWinter.BTN_ALPHA_PRESSED), border))
	button.add_theme_stylebox_override("focus", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, ThemeWinter.BTN_ALPHA_NORMAL), border_hover,
		ThemeWinter.BTN_RADIUS_HOVER, ThemeWinter.BTN_BORDER_WIDTH_HOVER))
	button.add_theme_stylebox_override("disabled", ThemeWinter.make_stylebox(
		Color(1.0, 1.0, 1.0, 0.08), Color(0.5, 0.55, 0.6, 0.35)))
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color",
		ThemeWinter.ICE_PALE if highlighted else ThemeWinter.TEXT_COLD_WHITE)
	button.add_theme_color_override("font_hover_color", ThemeWinter.ICE_PALE)
	button.add_theme_color_override("font_focus_color", ThemeWinter.ICE_PALE)
	button.add_theme_color_override("font_pressed_color", ThemeWinter.ICE_LIGHT)
	button.add_theme_color_override("font_disabled_color", Color(0.6, 0.64, 0.7, 0.5))


## Строка «подпись — значение» для списков внутри окна.
func make_row(label_text: String, value_text: String, accent: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var left := Label.new()
	left.text = label_text
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_font_size_override("font_size", 17)
	left.add_theme_color_override("font_color", Color(ThemeWinter.TEXT_COLD_WHITE, 0.92))
	row.add_child(left)
	var right := Label.new()
	right.text = value_text
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_theme_font_size_override("font_size", 17)
	right.add_theme_color_override("font_color",
		ThemeWinter.ICE_PALE if accent else Color(ThemeWinter.ICE_LIGHT, 0.85))
	row.add_child(right)
	return row


## Абзац текста внутри окна (титры, описания).
func make_paragraph(text: String, font_size: int = 16, centered: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(ThemeWinter.TEXT_COLD_WHITE, 0.88))
	return label


## Раздел внутри окна: подпись раздела.
func make_section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(ThemeWinter.ICE_LIGHT, 0.75))
	return label


## Тонкая линия-разделитель между блоками.
func make_divider() -> ColorRect:
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.color = Color(ThemeWinter.ICE_LIGHT, 0.18)
	return line


func _panel_style() -> StyleBoxFlat:
	var style := ThemeWinter.make_stylebox(
		Color(0.04, 0.06, 0.09, 0.97), Color(ThemeWinter.ICE_LIGHT, 0.55), 14.0, 1.5)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


func _animate_in() -> void:
	modulate.a = 0.0
	_panel.scale = Vector2(0.97, 0.97)
	_panel.pivot_offset = _panel.custom_minimum_size * 0.5
	if _appear_tween != null and _appear_tween.is_valid():
		_appear_tween.kill()
	_appear_tween = create_tween().set_parallel(true)
	_appear_tween.tween_property(self, "modulate:a", 1.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_appear_tween.tween_property(_panel, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_appear_tween.chain().tween_callback(_focus_initial)


func _focus_initial() -> void:
	var target := _initial_focus()
	if is_instance_valid(target) and target.is_visible_in_tree():
		target.grab_focus()


## Закрыть окно: сигнал closed, затем удаление узла.
func close() -> void:
	if _closing:
		return
	_closing = true
	closed.emit()
	if _appear_tween != null and _appear_tween.is_valid():
		_appear_tween.kill()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
