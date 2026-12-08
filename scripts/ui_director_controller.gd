class_name UIDirector
extends CanvasLayer
## ============================================================================
## ENTERPRISE UI DIRECTOR (Decoupled Reactive Architecture) — «Дрожь»
## CLASS: UIDirector (Attached to UI CanvasLayer node)
## ENGINE VERSION: Godot 4.x (Strict EventBus Mapping)
## ============================================================================
## UI-слой полностью автономен: реагирует ТОЛЬКО на события глобальной шины
## EventBus (reactive channels). Пауза (ESC) изолирована внутри UI, который
## работает на PROCESS_MODE_ALWAYS — потокобезопасный перехват ввода.
##
## СТИЛЬ: кованая сталь / кровь / золото (текстуры из UITextureFactory):
##   - HP «Viking Fortitude»: TextureProgressBar (iron_dark / blood_sludge /
##     steel_frame) + золотая «выгорающая подложка» (Impact Lag, TRANS_CUBIC);
##   - кровавая виньетка при HP < 25% с пульсацией;
##   - индикатор-клинок с 3 рунами (idle/windup/attack);
##   - босс-бар «Владыка Роботов»: золотой барельеф + агро-таймер растворения.

const RUNE_DIM := Color(1.0, 0.9, 0.5, 0.35)
const RUNE_WINDUP := Color(1.0, 0.45, 0.12)
const RUNE_FLASH := Color(1.0, 0.9, 0.4)
const RUNE_BASE := Color(1.0, 0.9, 0.5, 1.0)
const DOT_ACTIVE := Color(1.0, 0.22, 0.16)
const DOT_DONE := Color(0.18, 0.19, 0.24)
const FONT_RED := Color(0.95, 0.5, 0.45)
const FONT_MAIN := Color(0.92, 0.92, 0.88)
const FONT_DIM := Color(0.72, 0.74, 0.8)
## Палитра паузы — та же, что у главного меню (лёд, сталь, золото).
const PAUSE_STEEL := Color(0.10, 0.13, 0.18, 0.95)
const PAUSE_STEEL_HOVER := Color(0.16, 0.22, 0.30, 0.97)
const PAUSE_EDGE := Color(0.55, 0.72, 0.90, 0.55)
const PAUSE_EDGE_HOVER := Color(0.80, 0.68, 0.42, 0.9)
const PAUSE_ICE := Color(0.86, 0.96, 1.0)
const PAUSE_PLATE := Color(0.07, 0.10, 0.15, 0.92)
const PAUSE_SERIF: Array[String] = ["Georgia", "Palatino Linotype", "Times New Roman"]


const HP_LAG_DURATION := 0.4         # скорость «догоняния» выгорающей подложки
const BOSS_IDLE_FADE_TIME := 4.5     # сек без урона — кинематографичное растворение
const BOSS_FADE_DURATION := 0.6      # длительность fade-out босс-бара
const BOSS_DAMAGE_WINDOW := 0.8      # окно «недавнего урона» (заморозка таймера)
const BLOOD_THRESHOLD := 0.25        # порог кровавой ярости
const BLOOD_PULSE_MIN := 0.22        # деликатная пульсация (не «заливка экрана»)
const BLOOD_PULSE_MAX := 0.42        # верхняя граница пульсации виньетки

var player_hp_bar: TextureProgressBar
var hp_lag_bar: TextureProgressBar
var player_hp_label: Label
var target_panel: PanelContainer
var target_name: Label
var target_hp_white: TextureProgressBar
var target_hp_red: TextureProgressBar
var rhythm_label: Label
var blade_rect: TextureRect
var rune_segments: Array[TextureRect] = []
var hint_label: Label
var dots_box: HBoxContainer
var pause_dim: ColorRect
var pause_title: Label
var pause_plate: Panel
var pause_hint: Label
var context_toast: Label
var blood_vignette: ColorRect
var coins_label: Label
## Блок подсказок управления: скрывается под ReferenceHUD.
var controls_box: Control

var _current_target: Node = null
var _coins: int = 0
var _dots: Array[ColorRect] = []
var _rune_tweens: Array[Tween] = []
var _toast_tween: Tween
var _hp_lag_tween: Tween
var _target_hp_tween: Tween
var _blood_pulse_tween: Tween
var _blood_fade_tween: Tween
var _boss_fade_tween: Tween
var _blood_active := false
var _blood_toast_shown := false
var _game_over_flag := false
var _boss_idle_timer := 0.0
var _boss_took_damage_recently := false
var _boss_damage_window := 0.0

# Меню паузы и выбор слота сохранения (спецификация GameFlow).
var pause_menu_box: VBoxContainer
var save_overlay_box: VBoxContainer
var save_slot_buttons: Array[Button] = []
var _save_overlay_open := false

# Экран конца игры (смерть/победа, часть 4: игровой цикл).
var _end_dim: ColorRect
var _end_center: CenterContainer
var _end_title: Label
var _end_hint: Label
var _end_btn_load: Button
var _end_btn_menu: Button
var _end_btn_restart: Button
var _end_screen_shown := false


func _ready() -> void:
	# UI перехватывает ввод даже на паузе (get_tree().paused = true).
	process_mode = PROCESS_MODE_ALWAYS
	layer = 10

	_initialize_ui_nodes()

	# Полный декуплинг: все данные приходят через шину EventBus.
	_bind_to_event_channels()

	GameStateManager.state_changed.connect(_on_game_state_changed)


func _initialize_ui_nodes() -> void:
	var root := Control.new()
	# Имя нужно белому списку детектора оверлеев BugTracker (полноразмерные узлы).
	root.name = "root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- HP игрока «Viking Fortitude» (верхний левый): кованое железо + кровь.
	# Золотая «выгорающая подложка» чуть больше основной полосы — после урона
	# плавно догоняет текущее HP (Impact Lag, имитация тления углей).
	# Позиционирование через Anchors (TOP_LEFT + offsets) — корректно на любом
	# разрешении, включая Steam Deck 16:10 и 4K.
	hp_lag_bar = _make_tbar(
		UITextureFactory.iron_dark(),
		UITextureFactory.gold_antique(),
		UITextureFactory.steel_frame(),
		Vector2(266, 32)
	)
	hp_lag_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# set_anchors_preset сбрасывает offsets и пересчитывает размер по
	# минимальному, поэтому размер и позицию задаём ПОСЛЕ него — иначе полоса
	# снова расползётся по минимальному размеру текстуры.
	hp_lag_bar.position = Vector2(13, 11)
	hp_lag_bar.size = Vector2(266, 32)
	hp_lag_bar.max_value = 100.0
	hp_lag_bar.value = 100.0
	root.add_child(hp_lag_bar)

	player_hp_bar = _make_tbar(
		UITextureFactory.iron_dark(),
		UITextureFactory.blood_sludge(),
		UITextureFactory.steel_frame(),
		Vector2(260, 26)
	)
	player_hp_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	player_hp_bar.position = Vector2(16, 14)
	player_hp_bar.size = Vector2(260, 26)
	player_hp_bar.max_value = 100.0
	player_hp_bar.value = 100.0
	root.add_child(player_hp_bar)

	player_hp_label = Label.new()
	player_hp_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	player_hp_label.position = Vector2(20, 12)
	player_hp_label.size = Vector2(252, 30)
	player_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	player_hp_label.text = "100"
	_style_label(player_hp_label, 17, Color.WHITE)
	root.add_child(player_hp_label)

	# --- Кровавая виньетка (полноэкранная, HP < 25%).
	# ДОБАВЛЯЕТСЯ ПЕРВОЙ в иерархии: простой ColorRect БЕЗ текстуры и БЕЗ
	# шейдеров. Все текстовые Label (hint, controls, toasts, «ВЫ ПОГЛОЩЕНЫ»)
	# рендерятся ПОВЕРХ уже готового кадра — буфер шрифтов никогда не попадает
	# под полноэкранный оверлей (исключает Font Atlas Bleeding / белые линии).
	blood_vignette = ColorRect.new()
	# Имя нужно белому списку детектора оверлеев BugTracker.
	blood_vignette.name = "blood_vignette"
	blood_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Тёмный, ненавязчивый тон: виньетка подчёркивает опасность, но не
	# заливает экран яркой кровью (не выглядит как «HP на весь экран»).
	blood_vignette.color = Color(0.3, 0.02, 0.035, 1.0)
	blood_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blood_vignette.visible = false
	blood_vignette.modulate.a = 0.0
	root.add_child(blood_vignette)

	# --- Иконки-счётчики зачистки (центр снизу, над клинком).
	dots_box = HBoxContainer.new()
	dots_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dots_box.offset_bottom = -120
	dots_box.alignment = BoxContainer.ALIGNMENT_CENTER
	dots_box.add_theme_constant_override("separation", 10)
	root.add_child(dots_box)

	# --- Босс-бар «Владыка Роботов» (верхний центр): золотой барельеф.
	target_panel = PanelContainer.new()
	target_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	target_panel.offset_top = 12
	target_panel.visible = false
	target_panel.modulate.a = 1.0
	target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(target_panel)

	var gold_style := StyleBoxTexture.new()
	gold_style.texture = UITextureFactory.gold_antique()
	gold_style.texture_margin_left = 16
	gold_style.texture_margin_top = 14
	gold_style.texture_margin_right = 16
	gold_style.texture_margin_bottom = 14
	gold_style.draw_center = false
	gold_style.content_margin_left = 12
	gold_style.content_margin_top = 8
	gold_style.content_margin_right = 12
	gold_style.content_margin_bottom = 8
	target_panel.add_theme_stylebox_override("panel", gold_style)

	var inner_panel := PanelContainer.new()
	var iron_style := StyleBoxTexture.new()
	iron_style.texture = UITextureFactory.iron_dark()
	iron_style.texture_margin_left = 10
	iron_style.texture_margin_top = 8
	iron_style.texture_margin_right = 10
	iron_style.texture_margin_bottom = 8
	iron_style.content_margin_left = 10
	iron_style.content_margin_top = 6
	iron_style.content_margin_right = 10
	iron_style.content_margin_bottom = 8
	inner_panel.add_theme_stylebox_override("panel", iron_style)
	target_panel.add_child(inner_panel)

	var target_col := VBoxContainer.new()
	target_col.add_theme_constant_override("separation", 6)
	inner_panel.add_child(target_col)
	target_name = Label.new()
	target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_name.text = "ЦЕЛЬ"
	_style_label(target_name, 17, FONT_RED, 3)
	# «Металлический» отблеск: золотая обводка и тень.
	target_name.add_theme_color_override("font_outline_color", Color(0.55, 0.42, 0.1, 0.95))
	target_name.add_theme_color_override("font_shadow_color", Color(0.5, 0.36, 0.06, 0.65))
	target_col.add_child(target_name)

	var hp_stack := Control.new()
	hp_stack.custom_minimum_size = Vector2(360, 20)
	target_col.add_child(hp_stack)
	target_hp_red = _make_tbar(
		UITextureFactory.iron_dark(),
		UITextureFactory.flat_color(Color(1.0, 0.3, 0.22)),
		UITextureFactory.steel_frame(),
		Vector2(360, 20)
	)
	target_hp_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	target_hp_red.max_value = 100.0
	target_hp_red.value = 100.0
	hp_stack.add_child(target_hp_red)
	target_hp_white = _make_tbar(
		UITextureFactory.iron_dark(),
		UITextureFactory.flat_color(Color(0.95, 0.95, 0.95)),
		UITextureFactory.steel_frame(),
		Vector2(360, 20)
	)
	target_hp_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	target_hp_white.max_value = 100.0
	target_hp_white.value = 100.0
	hp_stack.add_child(target_hp_white)

	# --- Индикатор-клинок (нижний центр): лезвие + 3 руны + лейбл.
	# Anchor CENTER_BOTTOM + отрицательные оффсеты: панель всегда по центру
	# снизу, независимо от разрешения окна.
	var blade_panel := Control.new()
	blade_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	blade_panel.offset_left = -210
	blade_panel.offset_right = 210
	blade_panel.offset_top = -96
	blade_panel.offset_bottom = 0
	blade_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(blade_panel)

	rhythm_label = Label.new()
	rhythm_label.position = Vector2(0, 0)
	rhythm_label.size = Vector2(420, 44)
	rhythm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rhythm_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rhythm_label.text = "ЛКМ — атака"
	_style_label(rhythm_label, 24, FONT_MAIN, 4)
	blade_panel.add_child(rhythm_label)

	blade_rect = TextureRect.new()
	blade_rect.texture = UITextureFactory.steel_bright()
	blade_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	blade_rect.stretch_mode = TextureRect.STRETCH_SCALE
	blade_rect.size = Vector2(320, 30)
	blade_rect.position = Vector2(50, 46)
	blade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blade_rect.modulate = Color(0.92, 0.93, 1.0, 0.9)
	blade_panel.add_child(blade_rect)

	# Тёмные фаски сверху/снизу лезвия — готическая глубина.
	for dy in [0, 27]:
		var edge := ColorRect.new()
		edge.size = Vector2(320, 3)
		edge.position = Vector2(50, 46 + dy)
		edge.color = Color(0.02, 0.02, 0.04, 0.9)
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blade_panel.add_child(edge)

	# 3 рунических сегмента из золота, разделённых тёмными перемычками.
	_rune_tweens.clear()
	for i in range(3):
		var rune := TextureRect.new()
		rune.texture = UITextureFactory.gold_antique()
		rune.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rune.stretch_mode = TextureRect.STRETCH_SCALE
		rune.size = Vector2(40, 40)
		rune.position = Vector2(108.0 + float(i) * 82.0, 41)
		rune.pivot_offset = Vector2(20, 20)
		rune.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rune.modulate = RUNE_DIM
		blade_panel.add_child(rune)
		rune_segments.append(rune)
		_rune_tweens.append(null)
		if i < 2:
			var bridge := ColorRect.new()
			bridge.size = Vector2(14, 30)
			bridge.position = Vector2(162.0 + float(i) * 82.0, 46)
			bridge.color = Color(0.05, 0.05, 0.06, 0.92)
			bridge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			blade_panel.add_child(bridge)

	# --- Подсказка.
	hint_label = Label.new()
	hint_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint_label.offset_top = -24
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.text = "WASD — ходить  ·  ЛКМ — удар (комбо x3)  ·  Space/ПКМ — рывок  ·  ESC — пауза"
	_style_label(hint_label, 14, FONT_DIM)
	root.add_child(hint_label)
	
	# --- Счётчик монет (правый верхний угол).
	coins_label = Label.new()
	coins_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	coins_label.position = Vector2(-120, 14)
	coins_label.size = Vector2(100, 24)
	coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	coins_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coins_label.text = "🪙 0"
	_style_label(coins_label, 16, Color(1.0, 0.85, 0.2))
	root.add_child(coins_label)

	# --- Панель управления (слева-снизу).
	var controls := VBoxContainer.new()
	controls_box = controls
	controls.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	controls.offset_left = 16
	controls.offset_top = -168
	controls.offset_right = 16
	controls.offset_bottom = -36
	controls.add_theme_constant_override("separation", 4)
	root.add_child(controls)
	for line in [
		"WASD — движение",
		"Мышь — обзор камеры (как в шутере)",
		"ЛКМ — удар (комбо x3)",
		"Space / ПКМ — рывок (I-Frames)",
		"Камера — следует за взглядом (TPS)",
		"ESC — пауза",
	]:
		var lbl := Label.new()
		lbl.text = line
		_style_label(lbl, 14, FONT_DIM, 2)
		controls.add_child(lbl)

	# --- Контекстные обучающие тосты (центр, выше индикатора-клинка).
	context_toast = Label.new()
	context_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	context_toast.offset_bottom = -180
	context_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	context_toast.text = ""
	_style_label(context_toast, 22, Color(1.0, 0.92, 0.6), 4)
	context_toast.visible = false
	root.add_child(context_toast)

	# (Виньетка создаётся выше в иерархии — сразу после HP-баров, чтобы
	# текстовые Label рисовались поверх оверлея: защита от Font Atlas Bleeding.)

	# --- Пауза-меню.
	pause_dim = ColorRect.new()
	pause_dim.name = "pause_dim"
	pause_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_dim.color = Color(0.01, 0.02, 0.04, 0.78)
	pause_dim.visible = false
	root.add_child(pause_dim)

	# Ледяная плашка под заголовком — та же геометрия, что у «ДРОЖИ» в меню.
	pause_plate = Panel.new()
	pause_plate.name = "pause_plate"
	pause_plate.set_anchors_preset(Control.PRESET_CENTER)
	pause_plate.size = Vector2(440, 152)
	pause_plate.position = Vector2(-220, -176)
	var plate_box := StyleBoxFlat.new()
	plate_box.bg_color = PAUSE_PLATE
	plate_box.border_color = PAUSE_EDGE
	plate_box.set_border_width_all(2)
	plate_box.set_corner_radius_all(6)
	plate_box.shadow_color = Color(0, 0, 0, 0.55)
	plate_box.shadow_size = 10
	pause_plate.add_theme_stylebox_override("panel", plate_box)
	pause_plate.visible = false
	root.add_child(pause_plate)

	pause_title = Label.new()
	pause_title.set_anchors_preset(Control.PRESET_CENTER)
	pause_title.offset_left = -220
	pause_title.offset_right = 220
	pause_title.offset_top = -158
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.text = "ПАУЗА"
	pause_title.add_theme_font_override("font", _pause_font())
	_style_label(pause_title, 56, PAUSE_ICE, 5)
	pause_title.visible = false
	root.add_child(pause_title)

	pause_hint = Label.new()
	pause_hint.set_anchors_preset(Control.PRESET_CENTER)
	pause_hint.offset_left = -260
	pause_hint.offset_right = 260
	pause_hint.offset_top = -76
	pause_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_hint.text = "ESC — продолжить  ·  Ctrl+R — заново"
	_style_label(pause_hint, 18, Color(0.79, 0.71, 0.55), 3)
	pause_hint.visible = false
	root.add_child(pause_hint)

	# --- Меню паузы и выбор слота сохранения.
	_build_pause_menu(root)
	_build_save_overlay(root)
	_build_end_screen(root)


## Реактивное связывание с шиной: UI ничего не знает об игроке/врагах/уровне.
func _bind_to_event_channels() -> void:
	if not is_instance_valid(EventBus):
		push_error("CRITICAL: EventBus singleton missing in UIDirector ready phase.")
		return

	EventBus.player_hp_changed.connect(set_player_hp)
	EventBus.player_rhythm_triggered.connect(_on_player_rhythm)
	EventBus.player_died.connect(_on_player_died)
	EventBus.target_progress_changed.connect(set_score)
	EventBus.player_coins_changed.connect(_on_player_coins)

	# Реактивный Босс-бар: показываем при уроне роботу, прячем при его смерти.
	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.enemy_died.connect(_on_enemy_died)

	# Полная зачистка — победа.
	EventBus.level_completed.connect(_on_level_completed)

	BugTracker.step("UIDirector successfully linked to EventBus reactive channels.")


# --- ОБРАБОТЧИКИ ШИНЫ (Reactive Channels)

func _on_player_died() -> void:
	game_over(false, _dots.size(), _dots.size())


func _on_enemy_died(_enemy: Node3D) -> void:
	hide_target()


func _on_level_completed() -> void:
	game_over(true, _dots.size(), _dots.size())


func _on_enemy_damaged(enemy: Node3D, current_hp: float, max_hp: float) -> void:
	if is_instance_valid(enemy):
		# Агро-рефреш: мгновенное появление босс-бара, таймер растворения сброшен.
		_boss_idle_timer = 0.0
		_boss_took_damage_recently = true
		_boss_damage_window = BOSS_DAMAGE_WINDOW
		_show_boss_bar_instant()
		show_target(enemy, max_hp)
		set_target_hp(current_hp)


func _on_player_rhythm(state: String, combo_step: int) -> void:
	# Механика без ритм-окон: только индикация ступеней комбо через клинок.
	# Состояний "window"/"spam"/"miss" в шине НЕТ — не обрабатываем.
	set_rhythm(state, combo_step)


func _on_player_coins(amount: int) -> void:
	# Счётчик живёт в переменной, а не парсится обратно из текста лейбла.
	_coins += amount
	if coins_label != null:
		coins_label.text = "🪙 %d" % _coins


## Пауза изолирована здесь: UI на PROCESS_MODE_ALWAYS получает ввод даже при
## get_tree().paused = true (потокобезопасный перехват ESC из любого кадра).
func _unhandled_input(event: InputEvent) -> void:
	# На экранах смерти/победы Esc не переключает паузу (там только кнопки),
	# но Ctrl+R должен работать: мир стоит на паузе, и world.
	# _unhandled_input его уже не получит (узел приостановлен).
	if GameStateManager.state == GameStateManager.GameState.GAME_OVER:
		if event.is_action_pressed("restart"):
			GameFlow.start_new_game()
		return
	if event.is_action_pressed("ui_cancel"):
		if GameStateManager.state == GameStateManager.GameState.PAUSE_MENU:
			GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)
		elif GameStateManager.state == GameStateManager.GameState.GAMEPLAY:
			GameStateManager.change_state(GameStateManager.GameState.PAUSE_MENU)


func _on_game_state_changed(new_state: GameStateManager.GameState) -> void:
	var paused: bool = new_state == GameStateManager.GameState.PAUSE_MENU
	pause_dim.visible = paused
	pause_plate.visible = paused
	pause_title.visible = paused
	pause_hint.visible = paused
	pause_menu_box.visible = paused and not _save_overlay_open
	if not paused:
		_save_overlay_open = false
		save_overlay_box.visible = false

	# Шутер-режим: в бою курсор скрыт и захвачен, на паузе/в меню — видим.
	if paused or new_state == GameStateManager.GameState.GAME_OVER:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


## Агро-логика босс-бара: если игрок долго не бьёт робота — кинематографичное
## растворение (modulate.a -> 0 за 0.6s, затем visible = false).
func _process(delta: float) -> void:
	if get_tree().paused or not target_panel.visible:
		return
	if _boss_damage_window > 0.0:
		_boss_damage_window -= delta
		if _boss_damage_window <= 0.0:
			_boss_took_damage_recently = false
	if _boss_took_damage_recently:
		return
	_boss_idle_timer += delta
	if _boss_idle_timer >= BOSS_IDLE_FADE_TIME:
		_fade_out_boss_bar()


# ------------------------------------------------------------------ технические методы

func _make_tbar(under: Texture2D, progress: Texture2D, over: Texture2D, size: Vector2) -> TextureProgressBar:
	var bar := TextureProgressBar.new()

	# КРИТИЧНО. Текстуры HUD генерируются в полном разрешении 2048x2048.
	# У TextureProgressBar по умолчанию nine_patch_stretch = false, и тогда
	# минимальный размер узла РАВЕН размеру текстуры (2048x2048).
	# custom_minimum_size не может его уменьшить: итоговый размер считается как
	# max(custom_minimum_size, get_combined_minimum_size()). В итоге полоса
	# раздувалась на весь экран: красная заливка урона закрывала весь мир, а при
	# получении урона value уменьшался — красная часть сжималась, и сквозь неё
	# проступала серая текстура подложки. Ровно тот симптом, что описан.
	# nine_patch_stretch + поля маржина делают минимальный размер узла равным
	# сумме полей, а не 2048 — и полоса наконец занимает свою реальную область.
	bar.nine_patch_stretch = true
	bar.stretch_margin_left = 18
	bar.stretch_margin_right = 18
	# Вертикальные поля должны быть меньше высоты самой полосы, иначе
	# get_combined_minimum_size() по высоте превысит заданный размер и узел
	# расширится (360x20 -> 360x24 у босс-бара).
	bar.stretch_margin_top = 8
	bar.stretch_margin_bottom = 8
	# Смещение заливки: иначе при неполном HP кровь рисуется со сдвигом
	# относительно серой подложки.
	bar.texture_progress_offset = Vector2.ZERO

	bar.custom_minimum_size = size
	bar.size = size
	# ВНИМАНИЕ: у TextureProgressBar НЕТ свойства show_percentage (оно есть только
	# у ProgressBar) — процентный текст не отображается и так.
	bar.texture_under = under
	bar.texture_progress = progress
	bar.texture_over = over
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if OS.is_debug_build():
		print("[UI] TextureProgressBar создан, запрошенный размер: ", size,
			", min_size узла: ", bar.get_combined_minimum_size())
	return bar


func _style_label(label: Label, size: int, color: Color, outline: int = 2) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.03, 0.95))
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 3)


func set_hint(text: String) -> void:
	hint_label.text = text


func show_context_hint(text: String, duration: float = 3.2) -> void:
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	context_toast.text = text
	context_toast.visible = true
	context_toast.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(context_toast, "modulate:a", 1.0, 0.25)
	_toast_tween.tween_interval(duration)
	_toast_tween.tween_property(context_toast, "modulate:a", 0.0, 0.6)
	_toast_tween.tween_callback(func() -> void:
		context_toast.visible = false
	)


func set_player_hp(cur: float, max_value: float) -> void:
	var clamped := clampf(cur, 0.0, max_value)
	player_hp_bar.max_value = max_value
	player_hp_bar.value = clamped
	hp_lag_bar.max_value = max_value
	player_hp_label.text = str(int(maxf(0.0, cur)))

	# Impact Lag: золотая подложка плавно догоняет текущее HP (TRANS_CUBIC).
	if _hp_lag_tween and _hp_lag_tween.is_valid():
		_hp_lag_tween.kill()
	_hp_lag_tween = create_tween()
	_hp_lag_tween.tween_property(hp_lag_bar, "value", clamped, HP_LAG_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_update_blood_overlay(clamped, max_value)


func set_score(killed: int, total: int) -> void:
	if _dots.size() != total:
		for d in _dots:
			d.queue_free()
		_dots.clear()
		for i in range(total):
			var dot := ColorRect.new()
			dot.custom_minimum_size = Vector2(13, 13)
			dot.color = DOT_ACTIVE
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dots_box.add_child(dot)
			_dots.append(dot)
	for i in range(_dots.size()):
		_dots[i].color = DOT_DONE if i < killed else DOT_ACTIVE
		_dots[i].modulate.a = 0.35 if i < killed else 1.0


func show_target(node: Node, max_value: float) -> void:
	_current_target = node
	target_name.text = "ЦЕЛЬ"
	target_hp_white.max_value = max_value
	target_hp_red.max_value = max_value
	target_hp_white.value = max_value
	target_hp_red.value = max_value
	target_panel.visible = true


## Двухслойная полоса: белый маркер мгновенно, красная догоняет (TRANS_CUBIC).
func set_target_hp(cur: float) -> void:
	if _current_target == null or not is_instance_valid(_current_target):
		return
	var clamped := clampf(cur, 0.0, target_hp_white.max_value)
	target_hp_white.value = clamped
	if _target_hp_tween and _target_hp_tween.is_valid():
		_target_hp_tween.kill()
	_target_hp_tween = create_tween()
	_target_hp_tween.tween_property(target_hp_red, "value", clamped, HP_LAG_DURATION) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func hide_target() -> void:
	_current_target = null
	_boss_idle_timer = 0.0
	_boss_took_damage_recently = false
	_boss_damage_window = 0.0
	if _boss_fade_tween and _boss_fade_tween.is_valid():
		_boss_fade_tween.kill()
	target_panel.visible = false


func _show_boss_bar_instant() -> void:
	if _boss_fade_tween and _boss_fade_tween.is_valid():
		_boss_fade_tween.kill()
	target_panel.visible = true
	target_panel.modulate.a = 1.0


func _fade_out_boss_bar() -> void:
	_boss_idle_timer = 0.0
	if _boss_fade_tween and _boss_fade_tween.is_valid():
		_boss_fade_tween.kill()
	_boss_fade_tween = create_tween()
	_boss_fade_tween.tween_property(target_panel, "modulate:a", 0.0, BOSS_FADE_DURATION) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_boss_fade_tween.tween_callback(func() -> void:
		target_panel.visible = false
	)


## Индикатор-клинок: руны разгораются/вспыхивают по ступеням комбо.
func set_rhythm(state: String, combo_step: int = 0) -> void:
	match state:
		"windup":
			_rune_windup(combo_step)
			rhythm_label.text = "УДАР x%d" % maxi(combo_step, 1)
			rhythm_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.18))
		"attack":
			_rune_attack(combo_step)
			rhythm_label.text = "УДАР x%d" % maxi(combo_step, 1)
			rhythm_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
		_:
			# "idle" и любые неизвестные состояния — руны гаснут.
			_rune_idle()
			rhythm_label.text = "ЛКМ — атака"
			rhythm_label.add_theme_color_override("font_color", FONT_MAIN)


func reset_rhythm() -> void:
	set_rhythm("idle", 0)


## Windup: активная руна тускло разгорается оранжевым, остальные гаснут.
func _rune_windup(combo_step: int) -> void:
	var idx := clampi(combo_step - 1, 0, rune_segments.size() - 1)
	for i in range(rune_segments.size()):
		_kill_rune_tween(i)
		var rune := rune_segments[i]
		rune.scale = Vector2.ONE
		if i == idx:
			var tw := create_tween()
			tw.tween_property(rune, "modulate", RUNE_WINDUP, 0.28) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_rune_tweens[i] = tw
		else:
			var tw := create_tween()
			tw.tween_property(rune, "modulate", RUNE_DIM, 0.22) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_rune_tweens[i] = tw


## Attack: активная руна — яркая золотая вспышка со скейлом 1.25 -> 1.0.
func _rune_attack(combo_step: int) -> void:
	var idx := clampi(combo_step - 1, 0, rune_segments.size() - 1)
	for i in range(rune_segments.size()):
		_kill_rune_tween(i)
		var rune := rune_segments[i]
		if i == idx:
			rune.modulate = RUNE_FLASH
			rune.scale = Vector2(1.25, 1.25)
			var tw := create_tween()
			tw.tween_property(rune, "scale", Vector2.ONE, 0.16) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rune, "modulate", RUNE_BASE, 0.45) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_rune_tweens[i] = tw
		else:
			var tw := create_tween()
			tw.tween_property(rune, "modulate", RUNE_DIM, 0.25) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_rune_tweens[i] = tw


## Idle: все руны плавно гаснут до тусклого свечения (0.35).
func _rune_idle() -> void:
	for i in range(rune_segments.size()):
		_kill_rune_tween(i)
		var rune := rune_segments[i]
		rune.scale = Vector2.ONE
		var tw := create_tween()
		tw.tween_property(rune, "modulate", RUNE_DIM, 0.35) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_rune_tweens[i] = tw


func _kill_rune_tween(index: int) -> void:
	if index >= 0 and index < _rune_tweens.size():
		var tw: Tween = _rune_tweens[index]
		if tw != null and tw.is_valid():
			tw.kill()
		_rune_tweens[index] = null


# ------------------------------------------------------------------ кровавая виньетка

func _update_blood_overlay(cur: float, max_value: float) -> void:
	var ratio := cur / max_value if max_value > 0.0 else 0.0
	if ratio < BLOOD_THRESHOLD:
		if not _blood_active:
			_blood_active = true
			# Tween Reset: принудительно гасим незавершённый fade-out (если был),
			# затем чистим альфу и запускаем пульс с нуля — без наслоения
			# буферов очистки видеокарты и без конфликта с кэшем шрифтов.
			if _blood_fade_tween and _blood_fade_tween.is_valid():
				_blood_fade_tween.kill()
			_blood_fade_tween = null
			blood_vignette.visible = true
			blood_vignette.modulate.a = BLOOD_PULSE_MIN
			_start_blood_pulse()
			if not _blood_toast_shown:
				_blood_toast_shown = true
				show_context_hint("Кровавая ярость: HP ниже 25%!", 3.5)
	elif _blood_active:
		_blood_active = false
		_stop_blood_pulse()
		if _blood_fade_tween and _blood_fade_tween.is_valid():
			_blood_fade_tween.kill()
		_blood_fade_tween = create_tween()
		_blood_fade_tween.tween_property(blood_vignette, "modulate:a", 0.0, 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_blood_fade_tween.tween_callback(func() -> void:
			blood_vignette.visible = false
		)


func _start_blood_pulse() -> void:
	if _blood_pulse_tween and _blood_pulse_tween.is_valid():
		_blood_pulse_tween.kill()
	_blood_pulse_tween = create_tween().set_loops()
	_blood_pulse_tween.tween_property(blood_vignette, "modulate:a", BLOOD_PULSE_MAX, 0.9) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_blood_pulse_tween.tween_property(blood_vignette, "modulate:a", BLOOD_PULSE_MIN, 0.9) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_blood_pulse() -> void:
	if _blood_pulse_tween and _blood_pulse_tween.is_valid():
		_blood_pulse_tween.kill()


func game_over(win: bool, killed: int, total: int) -> void:
	if _game_over_flag:
		return
	_game_over_flag = true
	_stop_blood_pulse()
	rhythm_label.text = "ДЕРЕВНЯ ЧИСТА" if win else "ВЫ ПОГЛОЩЕНЫ"
	rhythm_label.add_theme_font_size_override("font_size", 42)
	rhythm_label.add_theme_color_override("font_color", Color(0.3, 0.85, 0.35) if win else Color(0.9, 0.18, 0.15))
	hint_label.text = "Ctrl+R — заново"
	for d in _dots:
		d.modulate.a = 0.15
	_show_end_screen(win)


# ------------------------------------------------------------------ меню паузы и сохранений

## Кнопки паузы (спецификация GameFlow): продолжить / сохранить / в меню.
func _build_pause_menu(root: Control) -> void:
	pause_menu_box = VBoxContainer.new()
	pause_menu_box.set_anchors_preset(Control.PRESET_CENTER)
	pause_menu_box.offset_left = -150
	pause_menu_box.offset_right = 150
	pause_menu_box.offset_top = 30
	pause_menu_box.add_theme_constant_override("separation", 12)
	pause_menu_box.visible = false
	root.add_child(pause_menu_box)

	var continue_btn := _make_menu_button("ПРОДОЛЖИТЬ")
	continue_btn.pressed.connect(_on_pause_continue)
	pause_menu_box.add_child(continue_btn)

	var save_btn := _make_menu_button("СОХРАНИТЬ")
	save_btn.pressed.connect(_toggle_save_overlay)
	pause_menu_box.add_child(save_btn)

	var menu_btn := _make_menu_button("В ГЛАВНОЕ МЕНЮ")
	menu_btn.pressed.connect(GameFlow.open_main_menu)
	pause_menu_box.add_child(menu_btn)


## Выбор слота сохранения поверх паузы: 5 кнопок с датой и наигранным временем.
func _build_save_overlay(root: Control) -> void:
	save_overlay_box = VBoxContainer.new()
	save_overlay_box.set_anchors_preset(Control.PRESET_CENTER)
	save_overlay_box.offset_left = -250
	save_overlay_box.offset_right = 250
	save_overlay_box.offset_top = -130
	save_overlay_box.add_theme_constant_override("separation", 10)
	save_overlay_box.visible = false
	root.add_child(save_overlay_box)

	var title := Label.new()
	title.text = "СОХРАНИТЬ ИГРУ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title, 24, Color(1.0, 0.85, 0.4), 4)
	save_overlay_box.add_child(title)

	for i in SaveManager.MAX_SLOTS:
		var slot_btn := _make_menu_button("Слот %d — пусто" % (i + 1))
		slot_btn.pressed.connect(_on_save_slot_pressed.bind(i))
		save_overlay_box.add_child(slot_btn)
		save_slot_buttons.append(slot_btn)

	var back := _make_menu_button("НАЗАД")
	back.pressed.connect(_toggle_save_overlay)
	save_overlay_box.add_child(back)


func _on_pause_continue() -> void:
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)


func _toggle_save_overlay() -> void:
	_save_overlay_open = not _save_overlay_open
	save_overlay_box.visible = _save_overlay_open
	pause_menu_box.visible = not _save_overlay_open
	if _save_overlay_open:
		_refresh_save_slots()


func _refresh_save_slots() -> void:
	var slots := SaveManager.get_slot_list()
	for i in save_slot_buttons.size():
		var meta: Dictionary = slots[i]
		if meta["exists"]:
			var dt := Time.get_datetime_string_from_unix_time(int(meta["timestamp_unix"]))
			save_slot_buttons[i].text = "Слот %d — %s · %s" % [
				i + 1, dt, _format_playtime(float(meta["playtime"])),
			]
		else:
			save_slot_buttons[i].text = "Слот %d — пусто" % (i + 1)


func _on_save_slot_pressed(slot: int) -> void:
	var world := get_tree().current_scene
	if world == null or not world.has_method("get_save_data"):
		show_context_hint("Здесь сохранение недоступно", 2.0)
		return
	if SaveManager.save_slot(slot, world.call("get_save_data")):
		show_context_hint("Сохранено в слот %d" % (slot + 1), 2.5)
		_refresh_save_slots()
	else:
		show_context_hint("Не удалось сохранить", 2.0)


func _make_menu_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(320, 48)
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_font_override("font", _pause_font())
	btn.add_theme_color_override("font_color", FONT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.5))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.72, 0.22))
	btn.add_theme_color_override("font_focus_color", Color(1.0, 0.88, 0.5))
	btn.add_theme_stylebox_override("normal", _pause_button_box(PAUSE_STEEL, PAUSE_EDGE, 1.0))
	btn.add_theme_stylebox_override("hover", _pause_button_box(PAUSE_STEEL_HOVER, PAUSE_EDGE_HOVER, 2.0))
	btn.add_theme_stylebox_override("pressed", _pause_button_box(PAUSE_STEEL_HOVER.darkened(0.15), PAUSE_EDGE_HOVER, 2.0))
	btn.add_theme_stylebox_override("focus", _pause_button_box(Color(0, 0, 0, 0), PAUSE_EDGE_HOVER, 1.0))
	return btn


## Серифный шрифт паузы — тот же набор, что у меню (системные, без ассетов).
func _pause_font() -> Font:
	var font := SystemFont.new()
	font.font_names = PAUSE_SERIF
	return font


## Кованая плашка кнопки: сталь + ледяная кромка, на наведении — золото.
func _pause_button_box(fill: Color, edge: Color, edge_width: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(int(edge_width))
	box.set_corner_radius_all(3)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 10.0
	box.content_margin_bottom = 10.0
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 6
	return box


func _format_playtime(seconds: float) -> String:
	var minutes := int(seconds) / 60
	if minutes >= 60:
		return "%d ч %02d мин" % [minutes / 60, minutes % 60]
	return "%d мин" % minutes


## Публичные монеты для сохранения/загрузки (счётчик живёт здесь).
func set_coins(value: int) -> void:
	_coins = value
	coins_label.text = "🪙 %d" % _coins


func get_coins() -> int:
	return _coins


# ------------------------------------------------------------------ конец игры (смерть/победа)

## Общий экран конца игры: затемнение, заголовок и кнопки.
## Победа: «Заново» + «В главное меню» (терять нечего — прогресс уже записан).
## Смерть: «Загрузить последнее» (если есть сейвы) либо «Заново» (если сейвов
## нет) + «В главное меню». Мир замирает после анимации затемнения — сначала
## успевает проиграться падение/победный кадр. Повторный вызов невозможен:
## гейт _end_screen_shown (плюс player.alive в take_damage).
func _build_end_screen(root: Control) -> void:
	_end_dim = ColorRect.new()
	_end_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_end_dim.visible = false
	root.add_child(_end_dim)

	_end_center = CenterContainer.new()
	_end_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_center.visible = false
	root.add_child(_end_center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	_end_center.add_child(box)

	# Плашка с заголовком и подсказкой — тот же язык, что у паузы и меню.
	var plate := PanelContainer.new()
	var plate_box := StyleBoxFlat.new()
	plate_box.bg_color = PAUSE_PLATE
	plate_box.border_color = PAUSE_EDGE
	plate_box.set_border_width_all(2)
	plate_box.set_corner_radius_all(6)
	plate_box.shadow_color = Color(0, 0, 0, 0.55)
	plate_box.shadow_size = 10
	plate_box.content_margin_left = 48.0
	plate_box.content_margin_right = 48.0
	plate_box.content_margin_top = 24.0
	plate_box.content_margin_bottom = 20.0
	plate.add_theme_stylebox_override("panel", plate_box)
	box.add_child(plate)

	var plate_column := VBoxContainer.new()
	plate_column.add_theme_constant_override("separation", 10)
	plate.add_child(plate_column)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_override("font", _pause_font())
	_style_label(_end_title, 56, Color(0.85, 0.28, 0.24), 6)
	plate_column.add_child(_end_title)

	_end_hint = Label.new()
	_end_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_end_hint, 18, Color(0.79, 0.71, 0.55), 3)
	plate_column.add_child(_end_hint)

	_end_btn_load = _make_menu_button("ЗАГРУЗИТЬ ПОСЛЕДНЕЕ СОХРАНЕНИЕ")
	_end_btn_load.pressed.connect(_on_end_load)
	box.add_child(_end_btn_load)

	_end_btn_restart = _make_menu_button("ЗАНОВО")
	_end_btn_restart.pressed.connect(GameFlow.start_new_game)
	box.add_child(_end_btn_restart)

	_end_btn_menu = _make_menu_button("В ГЛАВНОЕ МЕНЮ")
	_end_btn_menu.pressed.connect(GameFlow.open_main_menu)
	box.add_child(_end_btn_menu)


func _show_end_screen(win: bool) -> void:
	if _end_screen_shown:
		return
	_end_screen_shown = true
	if win:
		_end_title.text = "ДЕРЕВНЯ ЧИСТА"
		_end_title.add_theme_color_override("font_color", Color(0.55, 0.9, 0.68))
		_end_hint.text = "Все цели уничтожены."
		_end_btn_load.visible = false
		_end_btn_restart.visible = true
	else:
		_end_title.text = "ВЫ ПОГИБЛИ"
		_end_title.add_theme_color_override("font_color", Color(0.9, 0.22, 0.18))
		_end_hint.text = "Мир замер. Что дальше?"
		var has_save: bool = SaveManager.has_any_save()
		_end_btn_load.visible = has_save
		_end_btn_restart.visible = not has_save
	_end_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_end_dim.visible = true
	_end_center.visible = true
	var tw := create_tween()
	tw.tween_property(_end_dim, "color:a", 0.86, 0.5)
	tw.tween_callback(func() -> void:
		# Мир замирает: UI живёт на PROCESS_MODE_ALWAYS, кнопки работают.
		get_tree().paused = true
	)


func _on_end_load() -> void:
	var slot: int = SaveManager.most_recent_slot()
	if slot >= 0:
		GameFlow.continue_game(slot)
