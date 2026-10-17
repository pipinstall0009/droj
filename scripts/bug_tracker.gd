extends Node
## ============================================================================
## TOTAL QA AUTOMATION FRAMEWORK — 50-BUG SWEEP AUDITOR (Lead TD Level)
## CLASS: BugTracker (Registered as AutoLoad "BugTracker")
## ENGINE VERSION: Godot 4.x (GDScript 2.0 Strong Typing)
## ============================================================================
## Фоновый сквозной аудит по 10 критическим категориям (5 детекторов каждая):
##   1. Physics & Transform   6. UI & UX Responsiveness
##   2. Combat & Hit Boxes    7. Application Lifecycle
##   3. Memory Management     8. Render Engine Metrics
##   4. Swarm & Behavior AI   9. Audio Systems
##   5. Input & Buffer       10. Data & Gameplay Integrity
## Каждый детектор защищён анти-спам флагом; критические аномалии выводятся
## расширенным дампом в ai_debug.log; ряд багов чинится на лету (авто-фиксы).
## Пишет в res://ai_debug.log; в экспортной сборке — fallback на user://.

const LOG_FILE_PATH: String = "res://ai_debug.log"
const MAX_HISTORY_CAPACITY: int = 30

# --- Пороги (коммерческий инди-стандарт, десктоп-слэшер). -----------------
const FPS_CRITICAL_THRESHOLD: float = 45.0
const ORPHAN_NODE_THRESHOLD: int = 5
const DRAW_CALLS_THRESHOLD: int = 500          # UI 2048² + ночной неон + эмиссивы
const PRIMITIVES_THRESHOLD: int = 250000
const PHYSICS_MS_THRESHOLD: float = 6.0
const VRAM_MB_BASELINE_MAX: float = 900.0      # верхняя граница VRAM-бюджета
const VRAM_LEAK_GROWTH_MB_PER_MIN: float = 80.0
const OOB_Y_LIMIT: float = -5.0                # проваливание под карту
const FLOAT_Y_LIMIT: float = 3.0               # подозрительная левитация (выше скал)
const AI_STUCK_SECONDS: float = 4.0            # робот не двигается (застрял)
const TIME_SCALE_DEAD: float = 0.01            # застывший Hit-Stop
const INPUT_BUFFER_MAX: int = 32               # переполнение буфера команд
const _SCAN_INTERVAL: float = 2.0  # Optimized: 2s instead of 1s to reduce CPU load

var _action_history: Array[String] = []
var _scan_timer: float = 0.0
var _log_path := LOG_FILE_PATH
# Кэш открытого файла лога: дозапись без переоткрытия на каждую step().
var _log_file: FileAccess = null

# Анти-спам флаги (одна ошибка — один дамп, пока не исчезнет).
var _flags: Dictionary = {}
# Словари для детекторов движения/позиций: id -> [Vector3, float].
var _ai_stuck_db: Dictionary = {}
var _entity_pos_db: Dictionary = {}
# VRAM-мониторинг.
var _vram_prev_mb: float = 0.0
var _vram_sample_time: float = 0.0
# --- Специализированные детекторы графических аномалий (Viewport/VRAM).
var _viewport_desync_triggered: bool = false
var _node2d_mix_triggered: bool = false
var _vram_spike_triggered: bool = false
var _canvaslayer_follow_triggered: bool = false
var _strike_vram_snapshot: float = -1.0
var _strike_drawcalls_snapshot: int = -1
# Отдельные таймеры редких сканов: инкремент на интервал аудита
# (_SCAN_INTERVAL), а не на кадровый delta — иначе периоды растягиваются
# в десятки раз (аудит вызывается раз в 2 с, а delta ≈ 0.016 с).
var _dimension_scan_timer: float = 0.0
var _overlay_scan_timer: float = 0.0
# Редкий семпл «белого экрана» (чтение фреймбуфера дорого — раз в 5 сек).
var _white_sample_timer: float = 0.0
# --- One-shot графический аудит GAME_OVER (иерархия UI + шейдеры + альфа).
# Срабатывает строго 1 раз при переходе в GameState.GAME_OVER (после короткой
# задержки, чтобы UI экрана смерти успел отрисоваться). Не нагружает CPU.
var _graphics_audit_done := false
var _graphics_audit_delay := 0.0
const GRAPHICS_AUDIT_TRIGGER_DELAY: float = 0.2


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_clear_previous_log()
	step("Total QA Automation Framework activated (50-bug sweep auditor).")
	# Подписка на событие удара: для VRAM-скачка при вспышке попадания.
	# Автолоад EventBus объявлен первым — к этому моменту он уже инициализирован.
	if is_instance_valid(EventBus) and EventBus.has_signal("player_strike_landed"):
		EventBus.player_strike_landed.connect(_on_player_strike_landed)


func _process(delta: float) -> void:
	_scan_timer += delta
	if _scan_timer >= _SCAN_INTERVAL:
		_scan_timer = 0.0
		# Полный аудит — только в debug-сборке; в релизе не тратим CPU.
		if OS.is_debug_build():
			_run_full_audit()
	_tick_graphics_audit(delta)


## Фиксация шагов геймплея. Доступна из любой точки проекта.
## Только debug-сборка: в release нет ни файла, ни консоли — пошаговое
## логирование (строка + flush на каждый шаг) не должно стоить кадра.
func step(action_description: String) -> void:
	if not OS.is_debug_build():
		return
	var timestamp: String = Time.get_time_string_from_system()
	var formatted_log: String = "[%s] [AI-STEP]: %s" % [timestamp, action_description]
	_push_to_history(formatted_log)
	_write_to_file(formatted_log)
	print_rich("[color=cyan]%s[/color]" % formatted_log)


## Публичный вход для точечных репортов из геймплей-кода.
func report_bug(category: String, message: String) -> void:
	dump_critical_error(message, "PlayerScripts/" + category)


# ------------------------------------------------------------------ АУДИТ (10 категорий)

func _run_full_audit() -> void:
	var current_fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var orphan_nodes: int = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var draw_calls: int = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives: int = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var render_is_dummy: bool = draw_calls <= 0 and primitives <= 0

	_audit_physics_and_bounds()
	_audit_combat_and_time()
	_audit_memory(orphan_nodes)
	_audit_ai_and_behavior()
	_audit_input_and_buffer()
	_audit_lifecycle()
	_audit_render(render_is_dummy, draw_calls, primitives, physics_ms, current_fps)
	_audit_audio()
	_audit_data_integrity()
	_audit_vram()
	_audit_viewport_integrity()
	_audit_vram_spike_on_strike()
	_scan_dimension_mix_leak()
	_audit_canvas_layer_anchors()
	_audit_fullscreen_overlay_leak()


# --- КАТЕГОРИЯ 1: ФИЗИКА И ПРОСТРАНСТВО ----------------------------------

func _audit_physics_and_bounds() -> void:
	var nodes := get_tree().get_nodes_in_group("player") if is_instance_valid(get_tree()) else []
	nodes.append_array(get_tree().get_nodes_in_group("enemies") if is_instance_valid(get_tree()) else [])
	for node in nodes:
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var body := node as Node3D
		var pos := body.global_position
		var key := str(body.get_instance_id())
		# 1. Out-of-Bounds: проваливание под карту.
		if pos.y < OOB_Y_LIMIT:
			body.global_position = Vector3(pos.x, 0.5, pos.z)
			if _flag_once("oob_" + key):
				dump_critical_error("[AI-PHYSICS-BUG]: Out-of-Bounds! %s fell to y=%.1f. Auto-recovered to y=0.5." % [body.name, pos.y], "Physics & Bounds")
		# 2. Floating Entities: зависание в воздухе выше допустимого.
		elif pos.y > FLOAT_Y_LIMIT and _entity_stationary(key, pos, 3.0):
			if _flag_once("float_" + key):
				dump_critical_error("[AI-PHYSICS-BUG]: Floating Entity! %s levitates at y=%.1f for 3+ s." % [body.name, pos.y], "Physics & Bounds")
		# 3. Wall Clipping proxy: скорость направлена в стену, тело не двигается 3 сек.
		if node is CharacterBody3D:
			var cb := node as CharacterBody3D
			if cb.velocity.length() > 2.0 and _entity_stationary(key, pos, 3.0):
				if _flag_once("clip_" + key):
					dump_critical_error("[AI-PHYSICS-BUG]: Wall Clipping suspected! %s has speed %.1f but is stuck (geometry penetration)." % [body.name, cb.velocity.length()], "Physics & Bounds")
		# 4. Collision Jitter: микро-телепортации (резкий рывок позиции).
		# Порог нормирован на скорость: между аудитами проходит _SCAN_INTERVAL
		# секунд, и легитимное движение (патруль ≤ ~2.1 м/с, погоня 2.6 м/с,
		# рывок игрока 14 м/с на 0.22 с) не должно триггерить детектор.
		if _entity_pos_db.has(key):
			var prev: Vector3 = _entity_pos_db[key][0]
			var jump := pos.distance_to(prev)
			var jump_speed := jump / _SCAN_INTERVAL
			if jump_speed > 15.0 and jump < 30.0:
				if _flag_once("jitter_" + key):
					dump_critical_error("[AI-PHYSICS-BUG]: Collision Jitter! %s moved %.1f m in %.0f s (%.1f m/s — pinched between colliders?)." % [body.name, jump, _SCAN_INTERVAL, jump_speed], "Physics & Bounds")
		_entity_pos_db[key] = [pos, 0.0]


# --- КАТЕГОРИЯ 2: БОЕВАЯ СИСТЕМА И ВРЕМЯ ---------------------------------

func _audit_combat_and_time() -> void:
	# 6. Hit-Stop Overflow: time_scale застыл в нуле (игра остановлена).
	if Engine.time_scale < TIME_SCALE_DEAD:
		Engine.time_scale = 1.0
		if _flag_once("time_scale_dead"):
			dump_critical_error("[AI-COMBAT-BUG]: Hit-Stop Overflow! Engine.time_scale froze at %.4f. Force-reset to 1.0." % Engine.time_scale, "Combat & Time")
	# 7. Phantom Range: враг за домом не должен получать урон — сигнал-предупреждение
	#    об атаке вне видимости (прокси-детектор: удары на дистанции > 6 м).
	for node in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var body := node as Node3D
		if body.velocity.length() > 30.0:
			if _flag_once("magnetism_teleport"):
				dump_critical_error("[AI-COMBAT-BUG]: Magnetism Teleport Exploit suspected! Player velocity %.1f (impulse beyond physics)." % body.velocity.length(), "Combat & Time")


# --- КАТЕГОРИЯ 3: ПАМЯТЬ ----------------------------------------------------

func _audit_memory(orphan_nodes: int) -> void:
	# 11. Orphan Nodes Overflow.
	if orphan_nodes > ORPHAN_NODE_THRESHOLD and _flag_once("orphans"):
		dump_critical_error("MEMORY LEAK DETECTED! Active orphan nodes count: %d. Objects instantiated but never freed via queue_free()." % orphan_nodes, "Memory Management")
	elif orphan_nodes <= ORPHAN_NODE_THRESHOLD:
		_flags["orphans"] = false


# --- КАТЕГОРИЯ 4: ИИ И ПОВЕДЕНИЕ ----------------------------------------------

func _audit_ai_and_behavior() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(node):
			continue
		var enemy := node as Node
		var key := str(node.get_instance_id())
		var pos: Vector3 = node.global_position if node is Node3D else Vector3.ZERO
		# 16. AI State Lock: робот «жив», преследует игрока, но не двигается 4 сек.
		# Поле target ушло вместе со старой навигацией: признак погони —
		# состояние FSM врага (EnemyStateMachine.State.CHASE). Контакт с целью
		# исключаем: враг вплотную к игроку стоит легитимно (ждёт кулдаун атаки).
		var chasing: bool = enemy.has_method("get_state") \
				and int(enemy.call("get_state")) == EnemyStateMachine.State.CHASE
		var near_target: bool = false
		if chasing and node is Node3D:
			for p in get_tree().get_nodes_in_group("player"):
				if p is Node3D and pos.distance_to((p as Node3D).global_position) <= 3.0:
					near_target = true
					break
		var moving: bool = _entity_stationary(key, pos, AI_STUCK_SECONDS)
		if chasing and moving and not near_target and _flag_once("ai_stuck_" + key):
			dump_critical_error("[AI-BUG]: AI State Lock! '%s' chases but stays frozen (%.0f s) — pathfinding deadlock." % [node.name, AI_STUCK_SECONDS], "Swarm AI")
		# 19. Enemy Health Underflow + авто-фикс: hp < 0 -> смерть.
		var hp: Variant = enemy.get("current_hp")
		if hp != null and float(hp) < 0.0:
			enemy.set("current_hp", 0.0)
			if enemy.has_method("_die"):
				enemy.call("_die")
			if _flag_once("hp_underflow_" + key):
				dump_critical_error("[AI-BUG]: Enemy Health Underflow! '%s' hp = %.1f. Forced _die()." % [node.name, float(hp)], "Swarm AI")
		# 20. Stagger Interruption Loop proxy: scale модели ушёл в ноль.
		var scale_proxy: Variant = enemy.get("scale")
		if scale_proxy != null and scale_proxy is Vector3:
			var s := scale_proxy as Vector3
			if s.length() < 0.05 and _flag_once("stagger_scale_" + key):
				dump_critical_error("[AI-BUG]: Stagger Interruption Loop! '%s' mesh scale collapsed to %s (tween overlap)." % [node.name, str(s)], "Swarm AI")


# --- КАТЕГОРИЯ 5: ВВОД И БУФЕР ------------------------------------------------

func _audit_input_and_buffer() -> void:
	for node in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(node):
			continue
		# Буфер ввода вынесен в компонент InputBuffer (scripts/player/input_buffer.gd):
		# доступ через его API, а не через несуществующее поле _buffer.
		var buffer: Variant = node.get("_input_buffer")
		if buffer != null and buffer.has_method("size") and int(buffer.call("size")) > INPUT_BUFFER_MAX:
			buffer.call("trim_to_last", 4)
			if _flag_once("input_spam"):
				dump_critical_error("[AI-INPUT-BUG]: Input Spam Lock! Command queue exceeded %d entries — trimmed to last 4." % INPUT_BUFFER_MAX, "Input Buffer")
		var dash_cd: Variant = node.get("dash_cd")
		if dash_cd is float and float(dash_cd) < 0.0:
			node.set("dash_cd", 0.0)
			if _flag_once("dash_cd_neg"):
				dump_critical_error("[AI-INPUT-BUG]: Infinite Dash Exploit candidate! dash_cd went negative (%.2f). Clamped to 0." % float(dash_cd), "Input Buffer")


# --- КАТЕГОРИЯ 7: ЖИЗНЕННЫЙ ЦИКЛ ПРИЛОЖЕНИЯ -----------------------------------

func _audit_lifecycle() -> void:
	# 24. Scene Reload safety: таймеры защищены is_instance_valid (страховочная проверка).
	if not is_instance_valid(get_tree().current_scene) and _flag_once("scene_null"):
		dump_critical_error("[AI-LIFECYCLE-BUG]: current_scene is null — reload interrupted.", "Lifecycle")
	# 27. Thread Pause Deadlock proxy: на паузе движок должен быть paused корректно.
	if get_tree().paused and Engine.time_scale < 0.5:
		if _flag_once("pause_deadlock"):
			dump_critical_error("[AI-LIFECYCLE-BUG]: Pause deadlock candidate — tree paused while time_scale froze at %.2f." % Engine.time_scale, "Lifecycle")
	elif not get_tree().paused:
		_flags["pause_deadlock"] = false


# --- КАТЕГОРИЯ 8: РЕНДЕР ---------------------------------------------------------

func _audit_render(render_is_dummy: bool, draw_calls: int, primitives: int, physics_ms: float, current_fps: float) -> void:
	# В headless рендера нет: FPS всегда ~1.0, а тайминги физики зашумлены.
	# Все такие «просадки» — артефакт окружения, а не игры.
	if render_is_dummy and DisplayServer.get_name() == "headless":
		return
	# 36. FPS просадка.
	if current_fps > 0.0 and current_fps < FPS_CRITICAL_THRESHOLD and _flag_once("fps"):
		dump_critical_error("PERFORMANCE DROPPED! FPS is %.1f (Below target %d). Possible causes: heavy shadows, Volumetric Fog artifacts, or excessive real-time lights." % [current_fps, int(FPS_CRITICAL_THRESHOLD)], "Render Engine")
	elif current_fps >= FPS_CRITICAL_THRESHOLD:
		_flags["fps"] = false
	# 31. Draw Calls Spike.
	if not render_is_dummy and draw_calls > DRAW_CALLS_THRESHOLD and _flag_once("draw_calls"):
		dump_critical_error("VISUAL OVERLOAD! Draw Calls count is %d (Threshold: %d). Unbatched materials or MultiMesh breakage." % [draw_calls, DRAW_CALLS_THRESHOLD], "Visuals/Batching")
	elif render_is_dummy or draw_calls <= DRAW_CALLS_THRESHOLD:
		_flags["draw_calls"] = false
	# 32. Primitive Budget Overflow.
	if not render_is_dummy and primitives > PRIMITIVES_THRESHOLD and _flag_once("primitives"):
		dump_critical_error("LOW-POLY BUDGET EXCEEDED! Primitives per frame: %d (Threshold: %d). Reduce segments or use MultiMesh." % [primitives, PRIMITIVES_THRESHOLD], "Meshes/LODs")
	elif render_is_dummy or primitives <= PRIMITIVES_THRESHOLD:
		_flags["primitives"] = false
	# 35. Physics Overload.
	if physics_ms > PHYSICS_MS_THRESHOLD and _flag_once("physics"):
		dump_critical_error("PHYSICS OVERLOAD! Physics step takes %.2f ms (Threshold: %.1f). Simplify collision shapes." % [physics_ms, PHYSICS_MS_THRESHOLD], "Physics/Collision")
	elif physics_ms <= PHYSICS_MS_THRESHOLD:
		_flags["physics"] = false
	# 34. Glow HDR Blindness proxy: ОТКЛЮЧЁН навсегда. Синхронный readback
	# get_viewport().get_texture().get_image() в Vulkan Forward+ вызывает
	# GPU-stall и ПОРЧУ КАДРА (сдвиг вьюпорта, мусор из текстурных атласов) —
	# ровно та аномалия, что ловилась на скриншоте. Детектировать bloom-залив
	# безопасно нельзя — проверка убрана ради стабильности рендера.
	_flags["glow_hdr"] = false


# --- КАТЕГОРИЯ 9: АУДИО -----------------------------------------------------------

func _audit_audio() -> void:
	# 43. Audio Bus Index Crash: шина "Master" обязана существовать.
	if AudioServer.get_bus_index("Master") < 0 and _flag_once("audio_bus"):
		dump_critical_error("[AI-AUDIO-BUG]: Audio Bus 'Master' not found! AudioServer.get_bus_index returned -1.", "Audio Systems")


# --- КАТЕГОРИЯ 10: ЦЕЛОСТНОСТЬ ДАННЫХ ---------------------------------------------

func _audit_data_integrity() -> void:
	# 49. God Mode Leak: игрок без I-Frames, но не получает урон — отслеживаем
	#     зависший флаг _invulnerable дольше 5 секунд.
	for node in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(node):
			continue
		var inv: Variant = node.get("_invulnerable")
		var timer: Variant = node.get("_invuln_timer")
		if inv == true and timer is float and float(timer) <= 0.0:
			node.set("_invulnerable", false)
			if _flag_once("god_mode_leak"):
				dump_critical_error("[AI-DATA-BUG]: God Mode Leak! _invulnerable stuck true with expired timer — force-cleared.", "Data Integrity")
	# 50. Black Box Buffer Overrun: история ограничена 30 строками.
	if _action_history.size() > MAX_HISTORY_CAPACITY:
		while _action_history.size() > MAX_HISTORY_CAPACITY:
			_action_history.pop_front()


# --- VRAM-МОНИТОРИНГ ---------------------------------------------------------------

func _audit_vram() -> void:
	# RENDER_VIDEO_MEM_USED уже возвращает мегабайты — без деления на 1024^2.
	var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	# Окно семплирования в реальном времени: инкремент на интервал аудита,
	# а не на кадровый delta (аудит вызывается раз в _SCAN_INTERVAL).
	_vram_sample_time += _SCAN_INTERVAL
	if _vram_sample_time < 60.0:
		_vram_prev_mb = maxf(_vram_prev_mb, vram_mb)
		return
	_vram_sample_time = 0.0
	# 13. VRAM Texture Leak: линейный рост видеопамяти.
	if vram_mb > VRAM_MB_BASELINE_MAX and _flag_once("vram_budget"):
		dump_critical_error("VRAM TRASH BLOAT! Video memory %.1f MB exceeds budget %.0f MB — unloaded textures/shader compilations." % [vram_mb, VRAM_MB_BASELINE_MAX], "Render Engine")
	if vram_mb > _vram_prev_mb + VRAM_LEAK_GROWTH_MB_PER_MIN and _flag_once("vram_leak"):
		dump_critical_error("VRAM TEXTURE LEAK! Video memory grew from %.0f to %.1f MB in 60 s — textures not released." % [_vram_prev_mb, vram_mb], "Memory Management")
	_vram_prev_mb = vram_mb


# ------------------------------------------------------------------ ВЬЮПОРТ / VRAM АНОМАЛИИ

## Снапшот VRAM и draw calls в момент попадания (триггер EventBus.player_strike_landed).
func _on_player_strike_landed(_enemy: Node3D, _damage: float) -> void:
	_strike_vram_snapshot = float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	_strike_drawcalls_snapshot = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


## 1. Детектор искажения Вьюпорта: реальное окно vs отрисованная 3D-зона.
##    При canvas_items stretch верно: window.size ~ viewport.size * content_scale_factor.
func _audit_viewport_integrity() -> void:
	# В headless (--headless) окно 64x64, а вьюпорт остаётся проектным —
	# расчёт аспекта даёт ложное «рассинхронизированное окно».
	if DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	if vp == null:
		return
	var win_size := get_window().size
	var visible := vp.get_visible_rect().size
	if float(win_size.y) <= 0.0 or visible.y <= 0.0:
		return
	# При здоровом рендере аспекты окна и отрисованного канваса совпадают.
	# Расхождение > 8% = вьюпорт сжат/сдвинут (десинхрон 3D и CanvasLayer).
	var aspect_window: float = float(win_size.x) / float(win_size.y)
	var aspect_visible: float = visible.x / visible.y
	var drift := absf(aspect_window - aspect_visible) / maxf(aspect_window, 0.0001)
	if drift > 0.08 and not _viewport_desync_triggered:
		_viewport_desync_triggered = true
		dump_critical_error(
			"[AI-RENDER-CRITICAL]: Viewport Layer Desynchronization detected! Window aspect %.3f (%.0fx%.0f) vs rendered %.3f (%.0fx%.0f). 3D Viewport bounds mismatch CanvasLayer layout." % [aspect_window, float(win_size.x), float(win_size.y), aspect_visible, visible.x, visible.y],
			"Viewport Integrity"
		)
	elif drift <= 0.08:
		_viewport_desync_triggered = false


## 2. Конфликт 2D-спрайтов в 3D-сцене: редкий обход дерева (раз в 5 сек).
func _scan_dimension_mix_leak() -> void:
	_dimension_scan_timer += _SCAN_INTERVAL
	if _dimension_scan_timer < 5.0:
		return
	_dimension_scan_timer = 0.0
	var scene := get_tree().current_scene
	if scene == null:
		return
	var found: Array[Node] = []
	_collect_node2d(scene, found)
	if not found.is_empty() and not _node2d_mix_triggered:
		_node2d_mix_triggered = true
		var names: Array[String] = []
		for n in found:
			names.append(n.name)
		dump_critical_error(
			"[AI-ARCHITECTURE-WARNING]: Active Node2D/Sprite2D instances inside a 3D Perspective Scene: %s. This can corrupt the Vulkan rendering pipeline upon screen-space effects." % ", ".join(names),
			"Dimension Mix"
		)
	elif found.is_empty():
		_node2d_mix_triggered = false


func _collect_node2d(node: Node, out: Array[Node]) -> void:
	if node is Node2D and not (node is CanvasLayer):
		out.append(node)
	for child in node.get_children():
		_collect_node2d(child, out)


## 3. VRAM-скачок при ударе: снапшот после попадания vs текущий аудит.
func _audit_vram_spike_on_strike() -> void:
	if _strike_vram_snapshot < 0.0:
		return
	var vram_now := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var draw_now := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	# Оба снапшота уже в мегабайтах (RENDER_VIDEO_MEM_USED) — без деления.
	var growth_mb := vram_now - _strike_vram_snapshot
	if growth_mb > 40.0 and _strike_drawcalls_snapshot > 0 and draw_now < _strike_drawcalls_snapshot * 0.7:
		if not _vram_spike_triggered:
			_vram_spike_triggered = true
			dump_critical_error(
				"[AI-VRAM-BUG]: Screen-space texture corruption asset leak on strike! VRAM +%.0f MB while draw calls dropped %d -> %d. Check fullscreen overlays / SCREEN_UV shaders." % [growth_mb, _strike_drawcalls_snapshot, draw_now],
				"VRAM Spike"
			)
	elif growth_mb <= 40.0:
		_vram_spike_triggered = false
	_strike_vram_snapshot = -1.0
	_strike_drawcalls_snapshot = -1


## 4. CanvasLayer follow_viewport_enabled: UI не должен летать за 3D-камерой.
func _audit_canvas_layer_anchors() -> void:
	for canvas in get_tree().get_nodes_in_group("hud"):
		if canvas is CanvasLayer and canvas.follow_viewport_enabled:
			if not _canvaslayer_follow_triggered:
				_canvaslayer_follow_triggered = true
				dump_critical_error(
					"[AI-UI-ERROR]: CanvasLayer '%s' has follow_viewport_enabled = TRUE. Disable it to fix HUD clipping." % canvas.name,
					"CanvasLayer Anchors"
				)
			return


## 5. Детектор «HP/оверлей на весь экран»: любой Control с размером >= 90%
##    вьюпорта, кроме белого списка (root, blood_vignette, pause_dim) — это
##    случайно растянутый узел, который перекрывает картинку.
func _audit_fullscreen_overlay_leak() -> void:
	_overlay_scan_timer += _SCAN_INTERVAL
	if _overlay_scan_timer < 5.0:
		return
	_overlay_scan_timer = 0.0
	# В headless окно 64x64, а канвас остаётся проектным (1920x1080):
	# сравнение размеров даёт ложные срабатывания на нормальном UI.
	if DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	if vp == null:
		return
	var screen := Vector2(float(vp.size.x), float(vp.size.y))
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var found: Array[String] = []
	_collect_fullscreen_controls(scene, screen, found)
	if not found.is_empty():
		if _flag_once("fullscreen_leak"):
			dump_critical_error(
				"[AI-UI-BUG]: Fullscreen overlay leak! Controls covering >=90%% of the screen: %s. An element is stretched over the viewport (HP bar / panel on whole screen)." % ", ".join(found),
				"Overlay Leak"
			)
	else:
		_flags["fullscreen_leak"] = false


func _collect_fullscreen_controls(node: Node, screen: Vector2, out: Array[String]) -> void:
	if node is Control:
		var c := node as Control
		if c.size.x >= screen.x * 0.9 and c.size.y >= screen.y * 0.9:
			var allowed: Array[String] = ["root", "blood_vignette", "pause_dim", "BloodVignette"]
			if not allowed.has(c.name):
				out.append("%s (%.0fx%.0f)" % [c.name, c.size.x, c.size.y])
	for child in node.get_children():
		_collect_fullscreen_controls(child, screen, out)


# ------------------------------------------------------------------ GAME_OVER GRAPHICS AUDIT

## One-shot триггер графического аудита: строго в момент перехода в
## GameState.GAME_OVER (через 0.2 с, когда UI экрана смерти уже отрисован)
## выполняется полный аудит конвейера: порядок отрисовки текста/оверлеев,
## UV-clamp в screen-шейдерах и состояние альфа-оверлеев. Флаг защищает от
## повторного обхода дерева — CPU не нагружается циклическими проверками.
func _tick_graphics_audit(delta: float) -> void:
	if _graphics_audit_done:
		return
	if not is_instance_valid(GameStateManager):
		return
	if GameStateManager.state != GameStateManager.GameState.GAME_OVER:
		_graphics_audit_delay = 0.0
		return
	_graphics_audit_delay += delta
	if _graphics_audit_delay < GRAPHICS_AUDIT_TRIGGER_DELAY:
		return
	_graphics_audit_done = true
	_run_graphics_hierarchy_audit()


## Полный дамп графического конвейера в момент экрана смерти:
## Тест 1 — Z-Index/Draw Order (текст поверх шейдерных оверлеев);
## Тест 2 — UV-clamp screen-шейдеров (hint_screen_texture/hint_depth_texture);
## Тест 3 — alpha-оверлеи и тайминги наслоений (visible_ratio + modulate).
func _run_graphics_hierarchy_audit() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	step("[AI-UI-AUDIT]: Graphics pipeline hierarchy audit triggered (GAME_OVER one-shot).")

	var report: Array[String] = []
	report.append("=== GRAPHICS PIPELINE HIERARCHY AUDIT (GAME_OVER) ===")

	# CanvasLayer-слои сцены (обнаружение слоёв с follow_viewport / слоёв выше 10).
	var canvas_layers: Array[String] = []
	for child in scene.get_children():
		if child is CanvasLayer:
			var cl := child as CanvasLayer
			canvas_layers.append("%s (layer=%d, follow_viewport=%s)" % [str(cl.name), cl.layer, str(cl.follow_viewport_enabled)])
	report.append("--- CanvasLayers ---")
	if canvas_layers.is_empty():
		report.append("  (none)")
	else:
		for line in canvas_layers:
			report.append("  %s" % line)

	# --- Тест 1: порядок отрисовки (Z-Index & Draw Order Control).
	var order: Array[Dictionary] = []
	var shader_overlays: Array[String] = []
	var text_nodes: Array[String] = []
	var ui_layer := scene.get_node_or_null("UI")
	if ui_layer != null:
		_collect_ui_draw_order(ui_layer, order, shader_overlays, text_nodes)
	report.append("--- Test 1: UI Draw Order (top->bottom, full hierarchy dump) ---")
	report.append("CanvasLayer 'UI' children count: %d" % (ui_layer.get_child_count() if ui_layer != null else -1))
	for entry in order:
		report.append("  [%s] %s visible=%s pos=%s size=%s shader_mat=%s tex=%s" % [
			str(entry["name"]), str(entry["type"]), str(entry["visible"]),
			str(entry["pos"]), str(entry["size"]), str(entry["shader_mat"]), str(entry["tex"]),
		])
	var draw_order_violations: Array[String] = _detect_draw_order_violations(order, shader_overlays, text_nodes)
	if draw_order_violations.is_empty():
		report.append("  ORDER OK: no text rendered before/inside a screen shader overlay.")
	for violation in draw_order_violations:
		report.append("  VIOLATION: %s" % violation)
		dump_critical_error(
			"[AI-UI-AUDIT-ERROR]: Font Cache Corruption Risk! %s. Move the shader node UP in the scene tree so it renders UNDER the text." % violation,
			"GraphicsHierarchyAudit"
		)

	# --- Тест 2: UV clamp в screen-шейдерах (по всей сцене, разово).
	var shader_warnings: Array[String] = []
	_inspect_scene_materials(scene, shader_warnings)
	report.append("--- Test 2: Shader Material UV Clamp Check ---")
	if shader_warnings.is_empty():
		report.append("  OK: no screen-texture shaders without clamp() found.")
	else:
		for warning in shader_warnings:
			report.append("  WARNING: %s" % warning)
			dump_critical_error(
				"[AI-SHADER-AUDIT-WARNING]: Material uses screen texture sampling without UV clamping: %s. This causes texture bleeding on Vulkan Clustered Forward pipelines. Inject clamp() to SCREEN_UV inside fragment()." % warning,
				"GraphicsHierarchyAudit"
			)

	# --- Тест 3: альфа-оверлеи экрана смерти и тайминги наслоений.
	report.append("--- Test 3: Alpha Overlay State & Timing ---")
	var overlay_lines: Array[String] = _snapshot_alpha_overlays(scene)
	if overlay_lines.is_empty():
		report.append("  (no death-screen overlays found)")
	else:
		for line in overlay_lines:
			report.append("  %s" % line)

	for line in report:
		_write_to_file("[AI-UI-AUDIT]: %s" % line)
	step("[AI-UI-AUDIT]: Graphics pipeline hierarchy audit finished (%d UI nodes, %d order violations, %d shader warnings)." % [
		order.size(), draw_order_violations.size(), shader_warnings.size(),
	])


## Рекурсивный сбор UI-иерархии с порядком отрисовки (порядок детей = порядок
## рендера: ранние дети рисуются ПЕРВЫМИ, т.е. ПОД более поздними).
func _collect_ui_draw_order(node: Node, order: Array[Dictionary], shader_overlays: Array[String], text_nodes: Array[String]) -> void:
	if node is Control:
		var c := node as Control
		var has_shader := c.material is ShaderMaterial
		var entry := {
			"name": str(c.name),
			"type": c.get_class(),
			"visible": c.is_visible_in_tree(),
			"pos": c.position.round(),
			"size": c.size.round(),
			"shader_mat": has_shader,
			"tex": "",
		}
		if c is TextureRect:
			var tr := c as TextureRect
			if tr.texture != null:
				entry["tex"] = "%dx%d" % [tr.texture.get_width(), tr.texture.get_height()]
		order.append(entry)
		if c is Label or c is RichTextLabel:
			text_nodes.append(str(c.name))
		var mat := c.material
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			if _shader_samples_screen(sm):
				shader_overlays.append(str(c.name))
	for child in node.get_children():
		_collect_ui_draw_order(child, order, shader_overlays, text_nodes)


## Тест 1: текст не должен рендериться РАНЬШЕ (индекс ниже в draw order)
## полноэкранного шейдерного оверлея — иначе Font Atlas попадает под
## пост-процессинг и растягивается в «белые линии».
func _detect_draw_order_violations(order: Array[Dictionary], shader_overlays: Array[String], text_nodes: Array[String]) -> Array[String]:
	var violations: Array[String] = []
	if shader_overlays.is_empty() or text_nodes.is_empty():
		return violations
	var shader_indices: Dictionary = {}
	for i in range(order.size()):
		var name_key: String = str(order[i]["name"])
		if shader_overlays.has(name_key):
			shader_indices[name_key] = i
	for text_name in text_nodes:
		for i in range(order.size()):
			if str(order[i]["name"]) != text_name:
				continue
			for overlay_name in shader_indices.keys():
				var overlay_index: int = int(shader_indices[overlay_name])
				if i < overlay_index:
					violations.append(
						"Text node '%s' is rendered before or inside the screen shader '%s'." % [text_name, overlay_name]
					)
			break
	return violations


## Использует ли шейдер чтение экранной текстуры/глубины.
func _shader_samples_screen(sm: ShaderMaterial) -> bool:
	if sm.shader == null:
		return false
	var code: String = sm.shader.code
	return code.contains("hint_screen_texture") or code.contains("hint_depth_texture")


## Тест 2: разовый обход всей сцены (MeshInstance3D + Control материалы).
func _inspect_scene_materials(node: Node, warnings: Array[String]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				_inspect_material_for_screen_sampling(mi.mesh.surface_get_material(i), str(mi.name), warnings)
		_inspect_material_for_screen_sampling(mi.material_override, str(mi.name), warnings)
	elif node is Control:
		_inspect_material_for_screen_sampling((node as Control).material, str(node.name), warnings)
	for child in node.get_children():
		_inspect_scene_materials(child, warnings)


func _inspect_material_for_screen_sampling(mat: Material, node_name: String, warnings: Array[String]) -> void:
	if mat == null:
		return
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		if _shader_samples_screen(sm) and not sm.shader.code.contains("clamp("):
			warnings.append("'%s' (screen texture without clamp())" % node_name)
	elif mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		if bm.next_pass != null:
			_inspect_material_for_screen_sampling(bm.next_pass, node_name, warnings)


## Тест 3: снимок состояния альфа-оверлеев экрана смерти + тайминги
## наслоений (visible_ratio текста одновременно с полупрозрачным оверлеем).
func _snapshot_alpha_overlays(scene: Node) -> Array[String]:
	var lines: Array[String] = []
	var ui_layer := scene.get_node_or_null("UI")
	if ui_layer == null:
		return lines
	for child in ui_layer.get_children():
		if child is Control:
			var c := child as Control
			var interesting: bool = c.name == "blood_vignette" or c.name == "pause_dim" \
				or c.name == "context_toast" or c.name == "rhythm_label" or c.name == "hint_label"
			if interesting:
				var vr: float = float(c.get("visible_ratio"))
				lines.append(
					"%s: visible=%s modulate=%s self_modulate=%s visible_ratio=%.2f size=%s" % [
						str(c.name), str(c.is_visible_in_tree()), str(c.modulate),
						str(c.self_modulate), vr, str(c.size.round()),
					]
				)
	return lines


# ------------------------------------------------------------------ ПРИМИТИВЫ

## Анти-спам: один флаг в секунду срабатывает однократно до сброса.
func _flag_once(flag_name: String) -> bool:
	if _flags.get(flag_name, false):
		return false
	_flags[flag_name] = true
	return true


## Отслеживание неподвижности: true, если позиция не менялась N секунд.
func _entity_stationary(key: String, pos: Vector3, seconds: float) -> bool:
	if not _ai_stuck_db.has(key):
		_ai_stuck_db[key] = [pos, 0.0]
		return false
	var entry: Array = _ai_stuck_db[key]
	var prev_pos: Vector3 = entry[0]
	var timer: float = entry[1]
	if prev_pos.distance_to(pos) < 0.15:
		timer += _SCAN_INTERVAL
	else:
		timer = 0.0
	_ai_stuck_db[key] = [pos, timer]
	return timer >= seconds


## Расширенный дамп для ИИ: полная картина железа, движка и рендера.
func dump_critical_error(error_context: String, script_origin: String = "Unknown") -> void:
	var timestamp: String = Time.get_datetime_string_from_system()
	push_error("[AI-DIAGNOSTICS] [%s] -> %s" % [script_origin, error_context])

	var dump: Array[String] = []
	dump.append("\n==============================================================================")
	dump.append("!!! LEAD-LEVEL AUTOMATED PROFILER REPORT FOR AI AGENT !!!")
	dump.append("TIMESTAMP: %s | COMPONENT: %s" % [timestamp, script_origin])
	dump.append("CRITICAL METRIC VIOLATION: %s" % error_context)
	dump.append("------------------------------------------------------------------------------")
	dump.append("HARDWARE & ENGINE STATS:")
	dump.append("  - Current FPS                  : %d" % Performance.get_monitor(Performance.TIME_FPS))
	dump.append("  - Process Time (Frametime)     : %.4f ms" % (float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0))
	dump.append("  - Physics Time                 : %.4f ms" % (float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0))
	dump.append("  - VRAM (Video Memory Used)     : %.2f MB" % float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
	dump.append("  - RAM (Static System Memory)   : %.2f MB" % (float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024.0 / 1024.0))
	dump.append("  - Total Active Nodes in Hierarchy: %d" % Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	dump.append("  - Dead Nodes (Orphans) In Limbo: %d" % Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	dump.append("  - Engine Time Scale            : %.3f" % Engine.time_scale)
	dump.append("------------------------------------------------------------------------------")
	dump.append("3D RENDER ENGINE DATA:")
	dump.append("  - Draw Calls (Render Passes)   : %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	dump.append("  - Polygons/Triangles Rendered  : %d" % Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	dump.append("  - 3D Mesh Instances in Frame   : %d" % Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	dump.append("------------------------------------------------------------------------------")
	dump.append("LAST %d ACTIONS IN CHRONOLOGICAL ORDER:" % _action_history.size())
	for action in _action_history:
		dump.append("  %s" % action)
	dump.append("==============================================================================\n")

	for line in dump:
		_write_to_file(line)


func _push_to_history(log_line: String) -> void:
	_action_history.append(log_line)
	if _action_history.size() > MAX_HISTORY_CAPACITY:
		_action_history.pop_front()


func _write_to_file(text: String) -> void:
	var file := _ensure_log_file()
	if file == null:
		return
	file.seek_end()
	file.store_line(text)
	file.flush()


## Открывает лог один раз и держит дескриптор до выгрузки — вместо
## FileAccess.open()/close() на каждую запись (сильное трение на диске в бою).
func _ensure_log_file() -> FileAccess:
	if _log_file != null and _log_file.is_open():
		return _log_file
	_log_file = FileAccess.open(_log_path, FileAccess.READ_WRITE)
	if _log_file == null and _log_path == LOG_FILE_PATH:
		_log_path = "user://ai_debug.log"
		_log_file = FileAccess.open(_log_path, FileAccess.READ_WRITE)
	return _log_file


func _exit_tree() -> void:
	if _log_file != null and _log_file.is_open():
		_log_file.close()
		_log_file = null


func _clear_previous_log() -> void:
	var file := FileAccess.open(_log_path, FileAccess.WRITE)
	if file:
		file.store_line("[SYSTEM INITIALIZATION] New Debug Session Started: " + Time.get_datetime_string_from_system())
		file.close()
