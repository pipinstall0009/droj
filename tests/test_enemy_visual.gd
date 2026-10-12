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
## Имена из Enemy.EMISSIVE_PARTS — на них завязаны штатные эффекты.
const EMISSIVE_PARTS: Array[String] = ["Eye_L", "Eye_R", "ChestStrip"]


func _ready() -> void:
	var world: Node = WORLD_SCENE.instantiate()
	add_child(world)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	if enemies.is_empty():
		printerr("[visual-test] FAIL: в мире нет врагов")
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
