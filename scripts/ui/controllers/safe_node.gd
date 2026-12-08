class_name SafeNode
extends Node
## ============================================================================
## SAFE NODE — базовый узел для UI-контроллеров.
## Зачем: контроллеры создаются кодом и живут в дереве сцены. Им нужны
## create_tween() и get_tree(), которых нет у RefCounted, но при этом нельзя
## терять подписки на сигналы при удалении узла.
##
## Что даёт:
##  - safe_connect(): подписка, которая автоматически снимается в _exit_tree().
##  - safe_disconnect_all(): ручная отписка (например, при закрытии панели).
##  - kill_tweens(): остановка активных твинов, чтобы не писали в мёртвые ноды.
##
## Наследники переопределяют _exit_tree() и вызывают super._exit_tree().
## ============================================================================

## Пары [сигнал, Callable] — что отписать при выходе из дерева.
var _safe_connections: Array[Array] = []
## Активные твины, созданные через track_tween().
var _tracked_tweens: Array[Tween] = []


## Подписка с автоматической отпиской. Повторная подписка на тот же сигнал
## тем же методом не создаёт дубль.
func safe_connect(sig: Signal, callable: Callable) -> void:
	# У Signal в Godot 4 нет is_valid(): проверяем владельца сигнала и Callable.
	if not sig.get_object() is Object or not callable.is_valid():
		push_warning("[SafeNode] Некорректная подписка: %s" % name)
		return
	if sig.is_connected(callable):
		return
	sig.connect(callable)
	_safe_connections.append([sig, callable])


## Снимает все подписки, оформленные через safe_connect().
func safe_disconnect_all() -> void:
	for pair: Array in _safe_connections:
		var sig: Signal = pair[0]
		var callable: Callable = pair[1]
		# Владелец сигнала мог быть удалён — тогда отписываться не от чего.
		if is_instance_valid(sig.get_object()) and sig.is_connected(callable):
			sig.disconnect(callable)
	_safe_connections.clear()


## Создаёт твин и запоминает его: при выходе из дерева он будет остановлен.
func track_tween() -> Tween:
	var tw: Tween = create_tween()
	_tracked_tweens.append(tw)
	return tw


## Останавливает все запомненные твины и чистит список.
func kill_tweens() -> void:
	for tw: Tween in _tracked_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_tracked_tweens.clear()


func _exit_tree() -> void:
	safe_disconnect_all()
	kill_tweens()
