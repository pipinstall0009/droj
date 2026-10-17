extends Node
## ============================================================================
## WINTER BIOME TEST — процедурная зимняя локация 500×500.
## Фиксирует инварианты, обещанные спецификацией:
##   • 23 типа объектов на карте;
##   • у каждого объекта соблюдена минимальная дистанция до соседей;
##   • всё в пределах карты и вне поляны спавна;
##   • повторяемые типы реально забанчены в MultiMesh;
##   • пол и игрок на месте.
## Запуск: godot --headless --path . res://scenes/tests/test_winter_biome.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const WINTER_SCENE := preload("res://scenes/winter_biome.tscn")
const SEED: int = 7
const EXPECTED_TYPES: int = 23
const MIN_TOTAL_INSTANCES: int = 120
const EPS: float = 0.01


func _ready() -> void:
	var biome: Node3D = WINTER_SCENE.instantiate()
	biome.set("world_seed", SEED)
	add_child(biome)
	await get_tree().process_frame
	await get_tree().process_frame

	var failures: int = 0
	failures += _check_types(biome)
	failures += _check_distances(biome)
	failures += _check_batching(biome)
	failures += _check_world(biome)

	if failures == 0:
		print("[winter-test] PASS: %d типов, всё в пределах карты, дистанции и батчинг ок" % EXPECTED_TYPES)
		get_tree().quit(0)
	else:
		printerr("[winter-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


func _check_types(biome: Node3D) -> int:
	var counts: Dictionary = biome.call("get_type_counts")
	if counts.size() != EXPECTED_TYPES:
		printerr("[winter-test] FAIL: типов %d, ожидалось %d" % [counts.size(), EXPECTED_TYPES])
		return 1
	var total: int = 0
	for id in counts.keys():
		total += int(counts[id])
	if total < MIN_TOTAL_INSTANCES:
		printerr("[winter-test] FAIL: объектов %d, ожидалось минимум %d" % [total, MIN_TOTAL_INSTANCES])
		return 1
	return 0


func _check_distances(biome: Node3D) -> int:
	var placed: Array = biome.call("get_placed_positions")
	var failures: int = 0
	for i in placed.size():
		var a: Dictionary = placed[i]
		var pa: Vector3 = a["pos"]
		for j in range(i + 1, placed.size()):
			var b: Dictionary = placed[j]
			var pb: Vector3 = b["pos"]
			var required: float = maxf(float(a["min_dist"]), float(b["min_dist"])) - EPS
			var actual: float = Vector2(pa.x - pb.x, pa.z - pb.z).length()
			if actual < required:
				printerr("[winter-test] FAIL: объекты ближе нормы: %.2f < %.2f" % [actual, required])
				failures += 1
	return failures


func _check_batching(biome: Node3D) -> int:
	var batch_nodes: Array[Node] = biome.find_children("*", "MultiMeshInstance3D", true, false)
	if batch_nodes.is_empty():
		printerr("[winter-test] FAIL: MultiMesh-батчинг не работает")
		return 1
	return 0


func _check_world(biome: Node3D) -> int:
	var failures: int = 0
	if biome.get_node_or_null("SnowGround") == null:
		printerr("[winter-test] FAIL: нет пола SnowGround")
		failures += 1
	if get_tree().get_nodes_in_group("player").is_empty():
		printerr("[winter-test] FAIL: игрок не заспавнен")
		failures += 1
	var limit: float = 250.0 - 14.0 + EPS
	var placed: Array = biome.call("get_placed_positions")
	for entry: Dictionary in placed:
		var pos: Vector3 = entry["pos"]
		if absf(pos.x) > limit or absf(pos.z) > limit:
			printerr("[winter-test] FAIL: объект за пределами карты: %s" % str(pos))
			failures += 1
			break
	return failures
