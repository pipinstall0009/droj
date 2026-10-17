extends Node
## ============================================================================
## ENEMY VISUAL TEST — у каждого врага есть видимый силуэт.
## Регрессия: ActorSpawner собирает врага через Enemy.new(), поэтому MeshRoot
## и его части создаются кодом. Без них враг был полностью невидим, а каждый
## спавн писал критический дамп про отсутствующий MeshRoot.
## Запуск: godot --headless --path . res://scenes/tests/test_enemy_visual.tscn
## Экран не нужен: тест сам завершает процесс (exit code 0 = pass).
## ============================================================================

const WORLD_SCENE := preload("res://scenes/world.tscn")
const SETTLE_SECONDS := 1.0
## Части процедурного робота: Body, ChestStrip, Head, Eye_L, Eye_R, Arm.
const EXPECTED_PARTS := 6
## Столько врагов создаёт ActorSpawner (world.gd: TOTAL_ENEMIES).
const EXPECTED_ENEMIES := 8
## Имена из Enemy.EMISSIVE_PARTS — на них завязаны штатные эффекты.
const EMISSIVE_PARTS: Array[String] = ["Eye_L", "Eye_R", "ChestStrip"]


func _ready() -> void:
	var world: Node = WORLD_SCENE.instantiate()
	world.set("world_seed", 12345)
	add_child(world)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	# Изоляция: тест проверяет визуал врагов, а не их выживаемость в бою.
	# Пока игрок в мире, он успевает убить врага до проверки, и тест флакает.
	for player in get_tree().get_nodes_in_group("player"):
		player.queue_free()
	await get_tree().process_frame

	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	if enemies.size() != EXPECTED_ENEMIES:
		printerr("[visual-test] FAIL: ожидалось %d врагов, получено %d" % [EXPECTED_ENEMIES, enemies.size()])
		get_tree().quit(1)
		return

	var failures: int = 0
	for enemy in enemies:
		failures += _check_enemy(enemy)

	if failures == 0:
		print("[visual-test] PASS: %d врагов с видимым силуэтом по %d части" % [enemies.size(), EXPECTED_PARTS])
		get_tree().quit(0)
	else:
		printerr("[visual-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


func _check_enemy(enemy: Node) -> int:
	var mesh_root: Node3D = enemy.get_mesh_root()
	if mesh_root == null:
		printerr("[visual-test] FAIL: у '%s' нет MeshRoot" % enemy.name)
		return 1

	var parts: int = mesh_root.get_child_count()
	if parts < EXPECTED_PARTS:
		printerr("[visual-test] FAIL: у '%s' в MeshRoot только %d частей" % [enemy.name, parts])
		return 1

	for part_name in EMISSIVE_PARTS:
		var part: Node = mesh_root.get_node_or_null(part_name)
		if part == null:
			printerr("[visual-test] FAIL: у '%s' нет части '%s'" % [enemy.name, part_name])
			return 1
		if not (part as MeshInstance3D).visible:
			printerr("[visual-test] FAIL: часть '%s' у '%s' невидима" % [part_name, enemy.name])
			return 1

	return 0
