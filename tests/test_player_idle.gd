extends Node
## ============================================================================
## PLAYER IDLE TEST — страж: без ввода игрок не атакует, никто не гибнет.
## Повод: за несколько секунд простоя из группы "enemies" пропадал один враг,
## и это выглядело как «самоходный» игрок. Проверка фиксирует инвариант —
## без событий ввода не должно быть ни боевых событий, ни потерь, ни дрейфа.
## Запуск: godot --headless --path . res://scenes/tests/test_player_idle.tscn
## Экран не нужен: тест сам завершает процесс (exit code 0 = pass).
## ============================================================================

const WORLD_SCENE := preload("res://scenes/world.tscn")
const SETTLE_SECONDS := 1.0
const IDLE_SECONDS := 5.0
## Без ввода игрок не должен сдвинуться больше этого запаса (м).
const MAX_IDLE_DRIFT := 1.0

var _rhythm_events: int = 0


func _ready() -> void:
	EventBus.player_rhythm_triggered.connect(_on_rhythm)

	var world: Node = WORLD_SCENE.instantiate()
	world.set("world_seed", 12345)
	add_child(world)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	var enemies_before: int = get_tree().get_nodes_in_group("enemies").size()
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		printerr("[idle-test] FAIL: в мире нет игрока")
		get_tree().quit(1)
		return
	if enemies_before == 0:
		printerr("[idle-test] FAIL: в мире нет врагов")
		get_tree().quit(1)
		return
	var start_pos: Vector3 = (players[0] as Node3D).global_position

	# Ни одного события ввода не отправляем: ровно то, что видит игрок,
	# который отошёл от клавиатуры.
	await get_tree().create_timer(IDLE_SECONDS).timeout

	var enemies_after: int = get_tree().get_nodes_in_group("enemies").size()
	var end_pos: Vector3 = (players[0] as Node3D).global_position
	var drift: float = start_pos.distance_to(end_pos)

	var failures: int = 0
	if enemies_after != enemies_before:
		printerr("[idle-test] FAIL: врагов %d вместо %d — потери без ввода" % [enemies_after, enemies_before])
		failures += 1
	if _rhythm_events != 0:
		printerr("[idle-test] FAIL: %d боевых событий без ввода" % _rhythm_events)
		failures += 1
	if drift > MAX_IDLE_DRIFT:
		printerr("[idle-test] FAIL: игрок сместился на %.2f м без ввода" % drift)
		failures += 1

	if failures == 0:
		print("[idle-test] PASS: %.0f с без ввода — врагов %d, боевых событий 0, дрейф %.2f м" % [
			IDLE_SECONDS, enemies_after, drift,
		])
		get_tree().quit(0)
	else:
		printerr("[idle-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


func _on_rhythm(_state: String, _combo_step: int) -> void:
	_rhythm_events += 1
