extends Control
## ============================================================================
## ГЛАВНОЕ МЕНЮ в стиле референса (зимнее тёмное фэнтези):
##   • резная ледяная плашка с названием «ДРОЖЬ» по центру сверху;
##   • колонка кованых кнопок слева (руна на торце, заклёпки, скосы);
##   • пергамент с гербом внизу слева (последнее сохранение);
##   • медальон-компас с волком и фонарь внизу справа;
##   • строка версии в самом низу.
##
## Вся графика, кроме фона, рисуется кодом (CanvasItem.draw_*): рамки, скосы,
## заклёпки, руны, ледяные сколы. Фон — сгенерированная картина в assets/ui.
##
## Глобальные системы, к которым подключено меню:
##   • GameStateManager — меню переводит приложение в MAIN_MENU и слушает
##     state_changed, чтобы вернуть фокус, когда игра выходит в меню;
##   • MenuStateMachine — стек экранов: каждое окно это состояние MAIN/SAVES/
##     SETTINGS/CREDITS, «назад» и Esc идут через request_back;
##   • EventBus — прогресс зачистки и завершение уровня показываются тостом;
##   • SaveManager — пергамент и окно сохранений читают слоты;
##   • SettingsManager — окно настроек пишет значения сразу;
##   • TargetManager / QuestManager / InventoryManager — статистика и галерея.
## ============================================================================

const TITLE := "ДРОЖЬ"
const VERSION_TEXT := "Версия 1.0.3 // © Ancient Echoes Games 2026"
const BACKDROP_PATH := "res://assets/ui/menu_bg.jpg"
const SERIF_NAMES := ["Georgia", "Palatino Linotype", "Times New Roman"]

## Палитра референса: холодный металл + ледяная сталь + тёплый фонарь.
const STEEL := Color(0.42, 0.46, 0.53)
const STEEL_DARK := Color(0.16, 0.18, 0.22)
const ICE := Color(0.72, 0.9, 1.0)
const ICE_DEEP := Color(0.35, 0.62, 0.85)
const GOLD := Color(0.80, 0.68, 0.42)
const PARCHMENT := Color(0.79, 0.71, 0.55)
const WARM := Color(1.0, 0.72, 0.35)

var _font: Font
var _toast: Label
var _toast_tween: Tween


func _ready() -> void:
	# Группа для UIManager: пока меню в дереве, экраны открывают его окна,
	# а не полноэкранные сцены из UIManager.
	add_to_group("main_menu")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameStateManager.change_state(GameStateManager.GameState.MAIN_MENU)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_font = _make_font()
	_build_ui()
	_connect_global_systems()
	get_viewport().size_changed.connect(_layout)
	_layout()


## Подключение к глобальным системам: состояние приложения, стек экранов
## меню и шина событий. Все соединения проверяются на существование, чтобы
## меню не падало, если автолоад отключён в тестовой сцене.
func _connect_global_systems() -> void:
	if GameStateManager.has_signal("state_changed"):
		GameStateManager.state_changed.connect(_on_app_state_changed)
	if MenuStateMachine.has_signal("back_pressed"):
		MenuStateMachine.back_pressed.connect(_on_menu_back_requested)
	# Стек экранов не сбрасываем здесь: UIManager слушает state_changed и
	# пересоздаёт экран, а меню в этот момент ещё не достроено.
	if EventBus.has_signal("target_progress_changed"):
		EventBus.target_progress_changed.connect(_on_target_progress_changed)
	if EventBus.has_signal("level_completed"):
		EventBus.level_completed.connect(_on_level_completed)


## Приложение вернулось в меню (из паузы, смерти или победы): обновляем
## пергамент и возвращаем фокус на первую кнопку.
func _on_app_state_changed(new_state: GameStateManager.GameState) -> void:
	if new_state != GameStateManager.GameState.MAIN_MENU:
		return
	_update_parchment()
	_refresh_location_ui()
	if _overlay == null and not _buttons.is_empty() and is_instance_valid(_buttons[0]):
		_buttons[0].grab_focus()


## «Назад» из стека экранов меню: закрывает открытое окно, а если окна нет —
## ничего не делает (из главного меню назад некуда).
func _on_menu_back_requested() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.close()


## Прогресс зачистки из EventBus: тост в меню, чтобы игрок видел, сколько
## целей осталось, не заходя в статистику.
func _on_target_progress_changed(cleared: int, total: int) -> void:
	if total <= 0:
		return
	_show_toast("ЗАЧИЩЕНО ЦЕЛЕЙ: %d ИЗ %d" % [cleared, total])


func _on_level_completed() -> void:
	_show_toast("УРОВЕНЬ ЗАЧИЩЕН")


# ------------------------------------------------------------------ сборка

func _build_ui() -> void:
	# Фон: тёмная подложка (её проверяет тест меню) + картина поверх.
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.03, 0.05)
	add_child(bg)

	var picture := TextureRect.new()
	picture.name = "Artwork"
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BACKDROP_PATH):
		picture.texture = load(BACKDROP_PATH)
	add_child(picture)

	# Лёгкое затемнение по краям, чтобы кнопки читались на любой картинке.
	var shade := ShadeOverlay.new()
	shade.name = "Shade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var logo := LogoPlate.new()
	logo.name = "Logo"
	logo.title = TITLE
	logo.font = _font
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	_logo = logo

	_build_buttons()

	var parchment := ParchmentPanel.new()
	parchment.name = "Parchment"
	parchment.font = _font
	parchment.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(parchment)
	_parchment = parchment
	_update_parchment()

	var medallion := Medallion.new()
	medallion.name = "Medallion"
	medallion.font = _font
	medallion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(medallion)
	_medallion = medallion

	var lantern := Lantern.new()
	lantern.name = "Lantern"
	lantern.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lantern)
	_lantern = lantern

	var version := Label.new()
	version.text = VERSION_TEXT
	version.add_theme_font_override("font", _font)
	version.add_theme_font_size_override("font_size", 12)
	version.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78, 0.7))
	add_child(version)
	_version = version

	_toast = Label.new()
	_toast.modulate.a = 0.0
	_toast.add_theme_font_override("font", _font)
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.add_theme_color_override("font_color", GOLD)
	_toast.add_theme_constant_override("outline_size", 4)
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_toast)

	# Слой окон поверх меню: окна добавляются сюда, чтобы всегда быть сверху.
	_overlay_layer = Control.new()
	_overlay_layer.name = "OverlayLayer"
	_overlay_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay_layer)


func _build_buttons() -> void:
	var items: Array = [
		{ "text": "НОВАЯ ИГРА", "rune": "Н", "action": _start_new_game },
		{ "text": "ТЕСТОВОЕ ПОЛЕ", "rune": "П", "action": _start_test_field },
		{ "text": _location_caption(), "rune": "Л", "action": _open_locations },
		{ "text": "ЗАГРУЗИТЬ", "rune": "З", "action": _open_saves },
		{ "text": "НАСТРОЙКИ", "rune": "С", "action": _open_settings },
		{ "text": "ГАЛЕРЕЯ", "rune": "Г", "action": _open_gallery },
		{ "text": "СТАТИСТИКА", "rune": "Т", "action": _open_stats },
		{ "text": "ТИТРЫ", "rune": "И", "action": _open_credits },
		{ "text": "ВЫХОД", "rune": "В", "action": _open_quit_confirm },
	]
	_buttons = []
	for i in items.size():
		var item: Dictionary = items[i]
		var plate := MenuPlate.new()
		plate.name = "Menu_%d" % i
		plate.caption = str(item["text"])
		plate.rune = str(item["rune"])
		plate.font = _font
		plate.custom_minimum_size = Vector2(340.0, 52.0)
		plate.size = Vector2(340.0, 52.0)
		plate.pressed.connect(item["action"])
		add_child(plate)
		_buttons.append(plate)
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


## Подпись кнопки локации: «ЛОКАЦИЯ · ЕДИНЫЙ МИР».
func _location_caption() -> String:
	return "ЛОКАЦИЯ · %s" % str(GameFlow.current_location().get("title", ""))


## Обновить подпись кнопки локации и пергамент после выбора в окне.
func _refresh_location_ui() -> void:
	if _buttons.size() > 1:
		_buttons[1].caption = _location_caption()
		_buttons[1].refresh_caption()
	if _parchment != null:
		_parchment.location = str(GameFlow.current_location().get("subtitle", ""))
		_parchment.queue_redraw()


# ------------------------------------------------------------------ окна

## Открыть окно поверх меню. Второе окно не открывается: сначала закрывается
## текущее, чтобы не накладывались затемнения и перехват Esc.
## Состояние окна регистрируется в MenuStateMachine, поэтому «назад» и Esc
## идут через общий стек экранов, а не только через само окно.
func _open_overlay(overlay: MenuOverlay, state: MenuStateMachine.MenuState) -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = overlay
	overlay.closed.connect(_on_overlay_closed)
	_overlay_layer.add_child(overlay)
	MenuStateMachine.push_state(state)


func _on_overlay_closed() -> void:
	_overlay = null
	# Стек возвращается к MAIN: окно закрыто, следующий «назад» ничего не делает.
	MenuStateMachine.reset_to(MenuStateMachine.MenuState.MAIN)
	_refresh_location_ui()
	if not _buttons.is_empty() and is_instance_valid(_buttons[0]):
		_buttons[0].grab_focus()


func _open_locations() -> void:
	var overlay := LocationOverlay.new()
	overlay.name = "LocationOverlay"
	overlay.location_chosen.connect(func(_index: int) -> void: _refresh_location_ui())
	_open_overlay(overlay, MenuStateMachine.MenuState.MAIN)


func _open_saves() -> void:
	var overlay := SavesOverlay.new()
	overlay.name = "SavesOverlay"
	_open_overlay(overlay, MenuStateMachine.MenuState.SAVES)


func _open_settings() -> void:
	var overlay := SettingsOverlay.new()
	overlay.name = "SettingsOverlay"
	_open_overlay(overlay, MenuStateMachine.MenuState.SETTINGS)


func _open_gallery() -> void:
	var overlay := GalleryOverlay.new()
	overlay.name = "GalleryOverlay"
	_open_overlay(overlay, MenuStateMachine.MenuState.MAIN)


func _open_stats() -> void:
	var overlay := StatsOverlay.new()
	overlay.name = "StatsOverlay"
	_open_overlay(overlay, MenuStateMachine.MenuState.MAIN)


func _open_credits() -> void:
	var overlay := CreditsOverlay.new()
	overlay.name = "CreditsOverlay"
	_open_overlay(overlay, MenuStateMachine.MenuState.CREDITS)


func _open_quit_confirm() -> void:
	var overlay := ConfirmOverlay.new()
	overlay.name = "QuitOverlay"
	overlay.setup("Выйти из игры? Несохранённый прогресс будет потерян.", "ВЫЙТИ")
	overlay.confirmed.connect(GameFlow.quit_game)
	_open_overlay(overlay, MenuStateMachine.MenuState.MAIN)


# ------------------------------------------------------------------ раскладка

func _layout() -> void:
	var view: Vector2 = get_viewport_rect().size
	if view.x <= 0.0:
		return
	var button_w: float = 340.0
	var button_h: float = 52.0
	var gap: float = 10.0
	var left: float = maxf(view.x * 0.05, 40.0)
	# Верх колонки: при 8 кнопках она не должна упираться в пергамент.
	var top: float = minf(view.y * 0.24, view.y - 300.0 - float(_buttons.size()) * (button_h + gap))
	top = maxf(top, 24.0)
	for i in _buttons.size():
		var plate: Control = _buttons[i]
		plate.position = Vector2(left, top + float(i) * (button_h + gap))
		plate.size = Vector2(button_w, button_h)

	_logo.size = Vector2(minf(view.x * 0.58, 840.0), view.y * 0.215)
	_logo.position = Vector2((view.x - _logo.size.x) * 0.5, view.y * 0.02)

	var parchment_size := Vector2(420.0, 250.0)
	_parchment.size = parchment_size
	_parchment.position = Vector2(left, view.y - parchment_size.y - 44.0)

	var medallion_size := 212.0
	_medallion.size = Vector2(medallion_size, medallion_size)
	_medallion.position = Vector2(view.x - medallion_size - 118.0,
		view.y - medallion_size - 34.0)

	_lantern.size = Vector2(96.0, 166.0)
	_lantern.position = Vector2(view.x - 112.0, view.y - 186.0)

	_version.position = Vector2(18.0, view.y - 22.0)
	_toast.position = Vector2(view.x * 0.5 - 240.0, view.y * 0.72)
	_toast.size = Vector2(480.0, 24.0)


# ------------------------------------------------------------------ действия

## Esc — единый путь «назад» через стек меню: открытое окно закроется,
## в самом меню нажатие ничего не делает. Окна обрабатывают Esc первыми
## (MenuOverlay._unhandled_input), сюда событие доходит уже без окна.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		MenuStateMachine.request_back()


## Новая игра. Если автосейв уже есть, сначала спрашиваем подтверждение:
## иначе первая же минута в мире перезапишет последнюю точку сохранения.
func _start_new_game() -> void:
	if not _has_autosave():
		GameFlow.start_new_game()
		return
	var overlay := ConfirmOverlay.new()
	overlay.name = "NewGameOverlay"
	overlay.setup("Начать новую игру? Автосохранение прошлой игры будет перезаписано.",
		"НАЧАТЬ")
	overlay.confirmed.connect(GameFlow.start_new_game)
	_open_overlay(overlay, MenuStateMachine.MenuState.MAIN)


## Есть ли автосейв (слот GameFlow.AUTOSAVE_SLOT), который будет перезаписан.
func _has_autosave() -> bool:
	var slots: Array[Dictionary] = SaveManager.get_slot_list()
	if slots.size() <= GameFlow.AUTOSAVE_SLOT:
		return false
	return bool(slots[GameFlow.AUTOSAVE_SLOT].get("exists", false))



func _start_test_field() -> void:
	GameFlow.selected_location = 2
	GameFlow.start_new_game()

func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_running():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)


func _update_parchment() -> void:
	# Пергамент создаётся в _build_ui; до этого обновлять нечего.
	if _parchment == null or not is_instance_valid(_parchment):
		return
	var slot: int = SaveManager.most_recent_slot()
	if slot >= 0:
		_parchment.status = "СОХРАНЕНИЕ · СЛОТ %d" % (slot + 1)
	else:
		_parchment.status = "СОХРАНЕНИЙ НЕТ"
	_parchment.location = str(GameFlow.current_location().get("subtitle", ""))
	# Прогресс последней игры: цели из TargetManager, задания из QuestManager.
	# Если целей ещё нет (меню открыто до старта мира), строка пустая.
	var total: int = TargetManager.total_targets
	_parchment.progress = "" if total <= 0 else "ЦЕЛИ: %d / %d" % [
		TargetManager.cleared_targets, total]
	_parchment.quest = _active_quest_line()
	_parchment.queue_redraw()


## Первое активное задание одной строкой: «Пережить метель · 1/2».
func _active_quest_line() -> String:
	var quests: Array[Dictionary] = QuestManager.get_quests()
	if quests.is_empty():
		return ""
	var quest: Dictionary = quests[0]
	var stages: Array = quest.get("stages", [])
	var done: int = 0
	for stage: Dictionary in stages:
		if bool(stage.get("done", false)):
			done += 1
	return "%s · %d/%d" % [str(quest.get("title", "")), done, stages.size()]


func _make_font() -> Font:
	var system := SystemFont.new()
	system.font_names = PackedStringArray(SERIF_NAMES)
	return system


var _logo: LogoPlate
var _buttons: Array = []
var _parchment: ParchmentPanel
var _medallion: Medallion
var _lantern: Lantern
var _version: Label
## Открытое окно поверх меню (локации, галерея, титры, статистика, выход).
var _overlay: MenuOverlay = null
## Слой, в который добавляются окна: всегда выше кнопок и пергамента.
var _overlay_layer: Control


# ------------------------------------------------------------------ виджеты

## Ледяная плашка с названием: сколы, внутренний фацет, свечение букв.
class LogoPlate extends Control:
	var title: String = ""
	var font: Font

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var mid_y: float = h * 0.5
		var notch: float = h * 0.22

		# Внешний контур: прямоугольник со срезанными углами и «шипами».
		var outer := PackedVector2Array([
			Vector2(w * 0.08, 0.0), Vector2(w * 0.5, -notch * 0.25), Vector2(w * 0.92, 0.0),
			Vector2(w, mid_y), Vector2(w * 0.92, h), Vector2(w * 0.5, h + notch * 0.25),
			Vector2(w * 0.08, h), Vector2(0.0, mid_y),
		])
		draw_colored_polygon(outer, Color(0.07, 0.1, 0.15, 0.92))
		var outline := PackedVector2Array(outer)
		outline.append(outer[0])
		draw_polyline(outline, Color(0.62, 0.8, 0.95, 0.75), 2.0, true)
		var inner_line := PackedVector2Array([
			Vector2(w * 0.1, h * 0.06), Vector2(w * 0.5, h * 0.02), Vector2(w * 0.9, h * 0.06),
			Vector2(w * 0.94, h * 0.5), Vector2(w * 0.9, h * 0.94),
			Vector2(w * 0.5, h * 0.98), Vector2(w * 0.1, h * 0.94), Vector2(w * 0.06, h * 0.5),
		])
		var inner_closed := PackedVector2Array(inner_line)
		inner_closed.append(inner_line[0])
		draw_polyline(inner_closed, Color(0.5, 0.72, 0.9, 0.45), 1.2, true)
		for pnt in [Vector2(w * 0.5, h * 0.03), Vector2(w * 0.06, h * 0.5),
				Vector2(w * 0.94, h * 0.5)]:
			draw_colored_polygon(PackedVector2Array([
				pnt + Vector2(0.0, -6.0), pnt + Vector2(6.0, 0.0),
				pnt + Vector2(0.0, 6.0), pnt + Vector2(-6.0, 0.0),
			]), Color(0.8, 0.93, 1.0, 0.85))

		# Фацет внутри: светлая полоса по верхней кромке.
		var inner := PackedVector2Array([
			Vector2(w * 0.1, h * 0.1), Vector2(w * 0.9, h * 0.1),
			Vector2(w * 0.86, h * 0.3), Vector2(w * 0.14, h * 0.3),
		])
		draw_colored_polygon(inner, Color(0.55, 0.72, 0.88, 0.18))

		# Ледяные «сталактиты» по нижней кромке.
		for i in 7:
			var x: float = w * (0.16 + 0.68 * float(i) / 6.0)
			var drop: float = h * (0.08 + 0.05 * float(i % 3))
			draw_colored_polygon(PackedVector2Array([
				Vector2(x - 6.0, h * 0.98), Vector2(x + 6.0, h * 0.98),
				Vector2(x, h * 0.98 + drop),
			]), Color(0.66, 0.85, 1.0, 0.5))

		if font == null:
			return
		# Буквы: ручная разрядка, ледяной градиент двумя проходами и свечение.
		var font_size: int = int(h * 0.56)
		var spacing: float = h * 0.06
		var widths: Array[float] = []
		var total: float = 0.0
		for i in title.length():
			var ch: String = title.substr(i, 1)
			var cw: float = font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			widths.append(cw)
			total += cw + spacing
		total -= spacing
		var x: float = (w - total) * 0.5
		var baseline: float = mid_y + float(font_size) * 0.36

		for i in title.length():
			var ch: String = title.substr(i, 1)
			# Свечение позади буквы.
			draw_string(font, Vector2(x, baseline), ch, HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size, Color(0.55, 0.85, 1.0, 0.22))
			# Тёмная обводка (четыре смещения) и сама буква.
			for off in [Vector2(-2.0, 0.0), Vector2(2.0, 0.0),
					Vector2(0.0, -2.0), Vector2(0.0, 2.0)]:
				draw_string(font, Vector2(x, baseline) + off, ch,
					HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.05, 0.12, 0.2, 0.95))
			draw_string(font, Vector2(x, baseline), ch, HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size, Color(0.86, 0.96, 1.0))
			draw_string(font, Vector2(x, baseline - float(font_size) * 0.06), ch,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.55, 0.82, 1.0, 0.6))
			x += widths[i] + spacing


## Кованая кнопка: скосы, заклёпки, руна на торце, подсветка при наведении.
class MenuPlate extends Button:
	var caption: String = ""
	var rune: String = ""
	var font: Font

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(_refresh)
		mouse_exited.connect(_refresh)
		focus_entered.connect(_refresh)
		focus_exited.connect(_refresh)
		button_down.connect(_refresh)
		button_up.connect(_refresh)
		add_child(_make_label())

	func _make_label() -> Label:
		var label := Label.new()
		label.text = caption
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if font != null:
			label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.86))
		label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
		label.add_theme_constant_override("outline_size", 4)
		label.position = Vector2(30.0, 13.0)
		return label

	func _refresh() -> void:
		queue_redraw()

	## Сменить подпись на лету (кнопка локации переключает текст без пересборки).
	func refresh_caption() -> void:
		for child in get_children():
			if child is Label:
				(child as Label).text = caption
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var bevel: float = h * 0.42
		var active: bool = is_hovered() or has_focus()
		var down: bool = button_pressed

		var body := PackedVector2Array([
			Vector2(bevel, 0.0), Vector2(w - bevel * 0.55, 0.0),
			Vector2(w, h * 0.5), Vector2(w - bevel * 0.55, h),
			Vector2(bevel, h), Vector2(0.0, h * 0.5),
		])
		var base := Color(0.2, 0.22, 0.26, 0.94) if not down else Color(0.14, 0.16, 0.2, 0.96)
		if active and not down:
			base = base.lerp(Color(0.42, 0.5, 0.6), 0.35)
		draw_colored_polygon(body, base)

		# Верхний и нижний фацеты — «кованый» объём.
		draw_line(Vector2(bevel, 1.5), Vector2(w - bevel * 0.55, 1.5),
			Color(0.72, 0.78, 0.86, 0.55), 2.0)
		draw_line(Vector2(bevel, h - 1.5), Vector2(w - bevel * 0.55, h - 1.5),
			Color(0.06, 0.07, 0.09, 0.8), 2.0)

		var outline := PackedVector2Array(body)
		outline.append(body[0])
		draw_polyline(outline, Color(0.62, 0.66, 0.72, 0.8) if active
			else Color(0.42, 0.46, 0.52, 0.85), 1.6, true)

		# Заклёпки.
		for p in [Vector2(bevel * 0.75, h * 0.28), Vector2(bevel * 0.75, h * 0.72),
				Vector2(w - bevel * 0.9, h * 0.28), Vector2(w - bevel * 0.9, h * 0.72)]:
			draw_circle(p, 2.2, Color(0.7, 0.74, 0.8, 0.85))
			draw_circle(p + Vector2(0.0, 0.8), 1.2, Color(0.2, 0.22, 0.26, 0.9))

		# Руна на правом торце.
		if font != null and rune != "":
			var rune_box := Rect2(w - bevel * 0.55 - 34.0, h * 0.5 - 11.0, 22.0, 22.0)
			draw_rect(rune_box, Color(0.08, 0.1, 0.13, 0.9))
			draw_rect(rune_box, Color(0.5, 0.56, 0.64, 0.55), false, 1.0)
			draw_string(font, rune_box.position + Vector2(6.0, 16.0), rune,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
				Color(0.78, 0.9, 1.0, 0.9) if active else Color(0.62, 0.7, 0.78, 0.75))


## Пергамент с гербом: тёмный лист, рваный край, печать и статус сохранения.
class ParchmentPanel extends Control:
	var font: Font
	var status: String = "СОХРАНЕНИЙ НЕТ"
	## Выбранная локация — строка под статусом сохранения.
	var location: String = ""
	## Прогресс зачистки из TargetManager: «ЦЕЛИ: 3 / 12».
	var progress: String = ""
	## Активное задание из QuestManager: «Пережить метель · 1/2».
	var quest: String = ""

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var sheet := PackedVector2Array([
			Vector2(8.0, 10.0), Vector2(w * 0.5, 4.0), Vector2(w - 10.0, 12.0),
			Vector2(w - 4.0, h * 0.5), Vector2(w - 12.0, h - 8.0),
			Vector2(w * 0.45, h - 2.0), Vector2(10.0, h - 12.0),
			Vector2(2.0, h * 0.5),
		])
		draw_colored_polygon(sheet, PARCHMENT)
		var outline := PackedVector2Array(sheet)
		outline.append(sheet[0])
		draw_polyline(outline, Color(0.45, 0.36, 0.22, 0.85), 2.0, true)
		# Затемнение к низу и «обгоревшие» края.
		draw_rect(Rect2(8.0, h * 0.62, w - 20.0, h * 0.3), Color(0.45, 0.36, 0.22, 0.18))

		# Герб: щит с волком и снежинкой.
		var crest := Vector2(w - 62.0, 56.0)
		draw_colored_polygon(PackedVector2Array([
			crest + Vector2(-26.0, -26.0), crest + Vector2(26.0, -26.0),
			crest + Vector2(26.0, 6.0), crest + Vector2(0.0, 30.0),
			crest + Vector2(-26.0, 6.0),
		]), Color(0.55, 0.42, 0.2, 0.55))
		var wolf := PackedVector2Array([
			crest + Vector2(-12.0, -6.0), crest + Vector2(-4.0, -16.0),
			crest + Vector2(4.0, -16.0), crest + Vector2(12.0, -6.0),
			crest + Vector2(6.0, 10.0), crest + Vector2(0.0, 6.0),
			crest + Vector2(-6.0, 10.0),
		])
		draw_colored_polygon(wolf, Color(0.26, 0.2, 0.12, 0.85))

		if font != null:
			draw_string(font, Vector2(20.0, h * 0.36), "ХРОНИКА", HORIZONTAL_ALIGNMENT_LEFT,
				-1, 18, Color(0.28, 0.22, 0.14, 0.9))
			draw_string(font, Vector2(20.0, h * 0.52), status, HORIZONTAL_ALIGNMENT_LEFT,
				-1, 13, Color(0.34, 0.27, 0.16, 0.9))
			if location != "":
				draw_string(font, Vector2(20.0, h * 0.62), location, HORIZONTAL_ALIGNMENT_LEFT,
					-1, 12, Color(0.3, 0.24, 0.14, 0.85))
			if progress != "":
				draw_string(font, Vector2(20.0, h * 0.71), progress, HORIZONTAL_ALIGNMENT_LEFT,
					-1, 12, Color(0.28, 0.22, 0.13, 0.9))
			if quest != "":
				draw_string(font, Vector2(20.0, h * 0.79), quest, HORIZONTAL_ALIGNMENT_LEFT,
					-1, 12, Color(0.34, 0.27, 0.16, 0.85))
			draw_string(font, Vector2(20.0, h * 0.88), "Дрожь · зимнее выживание",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.4, 0.32, 0.2, 0.8))


## Медальон-компас: кольцо с рунами, цифры, волчья морда в центре.
class Medallion extends Control:
	var font: Font

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5
		draw_circle(c, r, Color(0.12, 0.13, 0.16, 0.96))
		draw_arc(c, r - 2.0, 0.0, TAU, 96, Color(0.62, 0.64, 0.66, 0.9), 3.0, true)
		draw_arc(c, r - 9.0, 0.0, TAU, 96, Color(0.3, 0.32, 0.36, 0.95), 6.0, true)
		draw_circle(c, r - 16.0, Color(0.86, 0.87, 0.84, 0.95))

		# Заклёпки по кольцу.
		for i in 12:
			var a: float = TAU * float(i) / 12.0
			draw_circle(c + Vector2(cos(a), sin(a)) * (r - 6.0), 2.4,
				Color(0.72, 0.7, 0.62, 0.9))

		# Снежная «морда» волка: морда, глаза, клыки.
		var face := Color(0.55, 0.58, 0.62, 0.95)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(-26.0, -14.0), c + Vector2(-10.0, -30.0),
			c + Vector2(10.0, -30.0), c + Vector2(26.0, -14.0),
			c + Vector2(14.0, 14.0), c + Vector2(0.0, 30.0),
			c + Vector2(-14.0, 14.0),
		]), face)
		draw_circle(c + Vector2(-10.0, -8.0), 3.0, Color(0.1, 0.12, 0.16, 0.95))
		draw_circle(c + Vector2(10.0, -8.0), 3.0, Color(0.1, 0.12, 0.16, 0.95))
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(-6.0, 10.0), c + Vector2(0.0, 22.0), c + Vector2(6.0, 10.0),
		]), Color(0.3, 0.32, 0.36, 0.9))

		# Цифры по кругу, как на референсе.
		if font != null:
			var marks := ["3", "6", "9", "10"]
			for i in marks.size():
				var a: float = TAU * float(i) / 4.0
				var p: Vector2 = c + Vector2(cos(a), sin(a)) * (r - 24.0)
				draw_string(font, p - Vector2(4.0, -5.0), marks[i],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.3, 0.28, 0.22, 0.95))


## Фонарь: кованая рамка, тёплое стекло и ореол света.
class Lantern extends Control:
	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		# Ореол.
		for i in 4:
			draw_circle(Vector2(w * 0.5, h * 0.6), 26.0 + float(i) * 10.0,
				Color(1.0, 0.7, 0.3, 0.05))
		# Рамка.
		draw_rect(Rect2(w * 0.24, h * 0.28, w * 0.52, h * 0.52), Color(0.16, 0.15, 0.13, 0.95))
		draw_rect(Rect2(w * 0.28, h * 0.32, w * 0.44, h * 0.44), Color(1.0, 0.72, 0.32, 0.85))
		draw_rect(Rect2(w * 0.28, h * 0.32, w * 0.44, h * 0.44), Color(0.62, 0.5, 0.3, 0.9), false, 2.0)
		# Крышка и основание.
		draw_colored_polygon(PackedVector2Array([
			Vector2(w * 0.18, h * 0.28), Vector2(w * 0.82, h * 0.28),
			Vector2(w * 0.68, h * 0.18), Vector2(w * 0.32, h * 0.18),
		]), Color(0.2, 0.19, 0.16, 0.96))
		draw_rect(Rect2(w * 0.2, h * 0.8, w * 0.6, h * 0.06), Color(0.2, 0.19, 0.16, 0.96))
		draw_line(Vector2(w * 0.5, h * 0.16), Vector2(w * 0.5, h * 0.08),
			Color(0.3, 0.3, 0.3, 0.9), 3.0)
		# Пламя.
		draw_circle(Vector2(w * 0.5, h * 0.56), 7.0, Color(1.0, 0.86, 0.55, 0.95))
		draw_circle(Vector2(w * 0.5, h * 0.53), 4.0, Color(1.0, 0.95, 0.8, 0.98))


## Затемнение по краям кадра: тёмные углы, как на референсе.
class ShadeOverlay extends Control:
	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var steps: int = 8
		for i in steps:
			var t: float = float(i) / float(steps)
			var alpha: float = 0.28 * (1.0 - t)
			draw_rect(Rect2(0.0, h * t * 0.5, w, h * 0.08), Color(0.0, 0.0, 0.02, alpha * 0.15))
