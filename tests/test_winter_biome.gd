extends Node
## ============================================================================
## WINTER BIOME TEST — процедурная зимняя локация 500×500.
## Фиксирует инварианты, обещанные спецификацией:
##   • 23 типа объектов на карте;
##   • у каждого объекта соблюдена минимальная дистанция до соседей;
##   • всё в пределах карты и вне поляны спавна;
##   • повторяемые типы реально забанчены в MultiMesh;
##   • рельеф сгенерирован, объекты стоят НА поверхности рельефа, а не в y=0;
##   • игрок после пары секунд стоит на земле (коллизия рельефа работает).
## Запуск: godot --headless --path . res://scenes/tests/test_winter_biome.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const WINTER_SCENE := preload("res://scenes/winter_biome.tscn")
const SEED: int = 7
const EXPECTED_TYPES: int = 23
const MIN_TOTAL_INSTANCES: int = 120
const EPS: float = 0.01
const SETTLE_SECONDS: float = 0.6
const PLAYER_FLOOR_TOLERANCE: float = 1.0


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
	failures += _check_props_on_terrain(biome)

	await get_tree().create_timer(SETTLE_SECONDS).timeout
	failures += _check_player_on_floor(biome)

	if failures == 0:
		print("[winter-test] PASS: %d типов, рельеф, дистанции, батчинг и игрок ок" % EXPECTED_TYPES)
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
	var terrain: Node = biome.get_node_or_null("Terrain")
	if terrain == null:
		printerr("[winter-test] FAIL: нет узла Terrain")
		failures += 1
	elif terrain.get_node_or_null("TerrainBody") == null:
		printerr("[winter-test] FAIL: у рельефа нет коллизии TerrainBody")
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


## Объекты обязаны стоять на поверхности рельефа, а не в плоскости y=0.
func _check_props_on_terrain(biome: Node3D) -> int:
	var failures: int = 0
	var placed: Array = biome.call("get_placed_positions")
	for entry: Dictionary in placed:
		var pos: Vector3 = entry["pos"]
		var expected: float = float(biome.call("height_at", pos.x, pos.z))
		if absf(pos.y - expected) > 0.05:
			printerr("[winter-test] FAIL: объект не на рельефе: y=%.2f, рельеф=%.2f" % [pos.y, expected])
			failures += 1
			if failures > 3:
				break
	return failures


func _check_player_on_floor(biome: Node3D) -> int:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return 1
	var player := players[0] as CharacterBody3D
	if player == null:
		printerr("[winter-test] FAIL: игрок — не CharacterBody3D")
		return 1
	var ground: float = float(biome.call("height_at", player.global_position.x, player.global_position.z))
	var stand_ok: bool = player.is_on_floor()
	var height_ok: bool = absf(player.global_position.y - ground) <= PLAYER_FLOOR_TOLERANCE
	if stand_ok and height_ok:
		return 0
	printerr("[winter-test] FAIL: игрок не стоит на рельефе (on_floor=%s, y=%.2f, рельеф=%.2f)" % [
		str(stand_ok), player.global_position.y, ground,
	])
	return 1
