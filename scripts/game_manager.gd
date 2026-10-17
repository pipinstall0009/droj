extends Node
## ============================================================================
## TIME DILATION & FRAME-FREEZE STACK MANAGER (Impact Matrix)
## CLASS: GameManager (Registered as AutoLoad "GameManager")
## ENGINE VERSION: Godot 4.x (GDScript 2.0 Strong Typing)
## ============================================================================
## Событийно-ориентированный менеджер импакта. Слушает EventBus:
## при попадании по врагу автоматически замораживает кадр (Hit-Stop).
##
## PRIORITY STACK: если за один кадр прилетает несколько сигналов об ударе
## (мульти-хит по толпе), фриз НЕ игнорируется, а углубляется — выбирается
## минимальный scale и максимальная длительность. Возврат к 1.0 — нелинейный
## cubic ease-out, убирающий микро-фризы физического потока.

signal hitstop_finished

const RECOVERY_CURVE: float = 2.5   # экспонента кубического ease-out

# Параметры текущего активного фриза.
var _active_duration: float = 0.0
var _active_timer: float = 0.0
var _active_scale: float = 1.0
var _is_frozen: bool = false


func _ready() -> void:
	# PROCESS_MODE_ALWAYS гарантирует работу таймера, когда мир игры заморожен.
	process_mode = PROCESS_MODE_ALWAYS
	_connect_to_event_infrastructure()


func _connect_to_event_infrastructure() -> void:
	if is_instance_valid(EventBus):
		# Слушаем успешные попадания игрока для автоматического вызова Hit-Stop.
		EventBus.player_strike_landed.connect(_on_player_strike_landed)
		BugTracker.step("GameManager successfully bound to EventBus pipelines.")
	else:
		push_error("CRITICAL: EventBus singleton is missing or invalid in GameManager ready phase.")


func _process(delta: float) -> void:
	if not _is_frozen:
		return
	# delta в PROCESS_MODE_ALWAYS возвращает реальное процессорное время.
	_active_timer -= delta

	if _active_timer <= 0.0:
		Engine.time_scale = 1.0
		_is_frozen = false
		hitstop_finished.emit()
		return

	# Математически точный кубический ease-out для плавного возврата скорости игры.
	var t: float = clampf(1.0 - (_active_timer / maxf(_active_duration, 0.001)), 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - t, RECOVERY_CURVE)
	# Интерполируем от глубокого фриза назад к нормальному течению времени (1.0).
	Engine.time_scale = lerpf(_active_scale, 1.0, eased)


## Глобальный метод заморозки кадра. Реализует паттерн Priority Stack.
func apply_hitstop(duration: float = 0.07, scale: float = 0.1) -> void:
	# Вне геймплея (победа/смерть) hit-stop не применяется: на последнем
	# убийстве он замедлял время прямо перед экраном GAME_OVER и выглядел
	# как зависание игры.
	if GameStateManager.state != GameStateManager.GameState.GAMEPLAY:
		return
	# Если игра уже заморожена — не сбрасываем вызов, а оцениваем приоритет.
	# Новый хит-стоп глубже (scale меньше) или дольше текущего остатка —
	# плавно расширяем окно заморозки, гарантируя импакт от мульти-хитов.
	if _is_frozen:
		if scale < _active_scale or duration > _active_timer:
			_active_scale = minf(scale, _active_scale)
			_active_duration = maxf(duration, _active_duration)
			_active_timer = _active_duration
			Engine.time_scale = _active_scale
			BugTracker.step("HITSTOP Stack Updated: Multi-hit detected. Priority Scale: %.2f" % _active_scale)
		return

	# Первичная инициализация фриза кадра.
	_is_frozen = true
	_active_duration = duration
	_active_timer = duration
	_active_scale = scale
	Engine.time_scale = scale
	BugTracker.step("HITSTOP Engaged: scale=%.2f for %.0f ms." % [scale, duration * 1000.0])


# --- ОБРАБОТЧИКИ СОБЫТИЙ ШИНЫ (EventBus Listeners)

func _on_player_strike_landed(enemy: Node3D, _damage_delivered: float) -> void:
	# Defensive Programming: валидируем пришедший объект врага.
	if is_instance_valid(enemy):
		# Базовый сочный фриз при попадании меча по роботу-ведьмаку.
		apply_hitstop(0.08, 0.08)