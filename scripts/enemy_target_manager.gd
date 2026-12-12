extends Node
## ============================================================================
## PRODUCTION LEVEL GAMEPLAY GOAL MANAGER (Decoupling / Defensive Programming)
## CLASS: TargetManager (Autoload singleton — глобально доступен как TargetManager)
## ============================================================================
## Автономный менеджер целей: единственный источник истины по прогрессу
## зачистки уровня. Защищён от двойного уничтожения и десинхронизации данных.
## NOTE: Не используем class_name — конфликтует с автолоадом с тем же именем.

signal progress_changed(cleared: int, total: int)
signal level_completed

## Общее количество целей, которое должно быть зачищено на уровне.
@export var total_targets: int = 8

## Текущий счетчик уничтоженных целей.
var cleared_targets: int = 0

## Флаг завершения уровня для предотвращения багов повторного срабатывания.
var _is_level_completed: bool = false


func _ready() -> void:
	BugTracker.step("TargetManager instantiated. Targets objective set to: %d" % total_targets)

	# Защита от критической ошибки геймдизайна.
	if total_targets <= 0:
		BugTracker.dump_critical_error(
			"Initial total_targets value is invalid (<= 0). Gameplay loop cannot start.",
			get_script().resource_path
		)
		total_targets = 1


## Публичный метод, вызываемый объектами при их уничтожении/зачистке.
## Сброс прогресса зачистки (используется при смене локации / «Новой игре»).
func reset(total: int) -> void:
	total_targets = maxi(total, 1)
	cleared_targets = 0
	_is_level_completed = false
	progress_changed.emit(cleared_targets, total_targets)
	if is_instance_valid(EventBus):
		EventBus.target_progress_changed.emit(cleared_targets, total_targets)


func register_target_destruction(target_node: Node3D) -> void:
	# Паттерн Defensive Programming: проверяем валидность пришедшего узла.
	if not is_instance_valid(target_node):
		BugTracker.dump_critical_error(
			"Received destruction register from an INVALID or already freed Node3D instance.",
			get_script().resource_path
		)
		return

	if _is_level_completed:
		BugTracker.step("Ignored target destruction: level is already in 'Completed' state.")
		return

	cleared_targets += 1
	BugTracker.step("Target cleared: '%s'. Progress: %d / %d" % [target_node.name, cleared_targets, total_targets])
	progress_changed.emit(cleared_targets, total_targets)
	if is_instance_valid(EventBus):
		EventBus.target_progress_changed.emit(cleared_targets, total_targets)

	# --- ТЕСТ НА ТИХИЕ ОШИБКИ И ЦЕЛОСТНОСТЬ ДАННЫХ ---
	if cleared_targets > total_targets:
		BugTracker.dump_critical_error(
			"Data Desynchronization! Cleared targets count (%d) exceeded Total Targets (%d)." % [cleared_targets, total_targets],
			get_script().resource_path
		)
		return

	if cleared_targets == total_targets:
		_execute_level_completion()


func _execute_level_completion() -> void:
	_is_level_completed = true
	BugTracker.step("SUCCESS: All %d targets have been successfully cleared. Triggering win state." % total_targets)
	level_completed.emit()
	if is_instance_valid(EventBus):
		EventBus.level_completed.emit()
