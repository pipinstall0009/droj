extends Node
## ============================================================================
## NAVIGATION TEST — интеграционный тест: мир собирается, NPC действительно
## двигаются. Регрессия, которую тест ловит: NavigationAgent3D без
## NavigationRegion3D возвращает позицию самого агента, итоговый intent
## обнуляется и враги замирают на месте.
##
## Запуск (без окна, exit code 0 = pass, 1 = fail):
##   godot --headless --path . res://scenes/tests/test_navigation.tscn
## ============================================================================

const WORLD_SCENE := preload("res://scenes/world.tscn")
const SETTLE_SECONDS := 1.5
const MOVE_SECONDS := 1.0
const MIN_TOTAL_TRAVEL := 1.0  # м: суммарное перемещение всех NPC за MOVE_SECONDS


func _ready() -> void:
	var world: Node = WORLD_SCENE.instantiate()
	world.set("world_seed", 12345)
	add_child(world)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	if enemies.is_empty():
		printerr("[nav-test] FAIL: no enemies spawned")
		get_tree().quit(1)
		return

	# Убираем игрока: без цели все NPC возвращаются в PATROL, поэтому тест
	# проверяет патрулирование, а не погоню за игроком.
	for player in get_tree().get_nodes_in_group("player"):
		player.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout

	var before: Array[Vector3] = []
	for enemy in enemies:
		before.append((enemy as Node3D).global_position)

	await get_tree().create_timer(MOVE_SECONDS).timeout

	var total_travel: float = 0.0
	for i in enemies.size():
		var enemy := enemies[i] as Node3D
		if not is_instance_valid(enemy):
			continue
		total_travel += before[i].distance_to(enemy.global_position)

	if total_travel < MIN_TOTAL_TRAVEL:
		printerr("[nav-test] FAIL: NPCs did not move (total travel %.2f m, expected >= %.2f)" % [total_travel, MIN_TOTAL_TRAVEL])
		get_tree().quit(1)
		return

	print("[nav-test] PASS: %d enemies moved %.2f m in %.1f s" % [enemies.size(), total_travel, MOVE_SECONDS])
	get_tree().quit(0)
