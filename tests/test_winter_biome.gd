extends Node
## ============================================================================
## WINTER BIOME TEST — чанковый зимний мир (часть 3).
## Проверяет: рельеф и его коллизия, игрок стоит на земле, вокруг игрока
## живут чанки (5×5 = 25), массовка забанчена в MultiMesh, луна с тенью,
## снегопад на месте. Старая проверка «23 типа» больше не актуальна: мир
## теперь чанковый, типы объектов — из генераторов части 1.
## Запуск: godot --headless --path . res://scenes/tests/test_winter_biome.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const WINTER_SCENE := preload("res://scenes/winter_biome.tscn")
const SEED: int = 12345
const SETTLE_SECONDS: float = 1.5
const EXPECTED_CHUNKS: int = 25
## 300 → 250: после BiomeMap периферийные чанки по плану — только силуэты.
## Настоящих объектов 296, порог с запасом.
const MIN_INSTANCES: int = 250
const MIN_MMI: int = 20
const PLAYER_FLOOR_TOLERANCE: float = 1.0


func _ready() -> void:
	# Предусловие: средний пресет (иначе число чанков зависит от настроек).
	SettingsManager.set_quality("medium")
	var biome: Node3D = WINTER_SCENE.instantiate()
	biome.set("world_seed", SEED)
	add_child(biome)
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	var failures: int = 0
	failures += _check_terrain(biome)
	failures += _check_player(biome)
	failures += _check_chunks(biome)
	failures += _check_lighting_and_snow(biome)

	if failures == 0:
		print("[winter-test] PASS: чанки, рельеф, игрок, луна и снегопад — ок")
		get_tree().quit(0)
	else:
		printerr("[winter-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


func _check_terrain(biome: Node3D) -> int:
	var terrain := biome.get_node_or_null("Terrain")
	if terrain == null:
		printerr("[winter-test] FAIL: нет узла Terrain")
		return 1
	if terrain.get_node_or_null("TerrainBody") == null:
		printerr("[winter-test] FAIL: у рельефа нет коллизии TerrainBody")
		return 1
	return 0


func _check_player(biome: Node3D) -> int:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		printerr("[winter-test] FAIL: игрок не заспавнен")
		return 1
	var player := players[0] as CharacterBody3D
	if player == null:
		printerr("[winter-test] FAIL: игрок — не CharacterBody3D")
		return 1
	var terrain := biome.get_node_or_null("Terrain")
	var ground: float = float(terrain.call("height_at", player.global_position.x, player.global_position.z))
	if not player.is_on_floor() or absf(player.global_position.y - ground) > PLAYER_FLOOR_TOLERANCE:
		printerr("[winter-test] FAIL: игрок не стоит на рельефе (on_floor=%s, y=%.2f, рельеф=%.2f)" % [
			str(player.is_on_floor()), player.global_position.y, ground,
		])
		return 1
	return 0


func _check_chunks(biome: Node3D) -> int:
	var streamer := biome.get_node_or_null("ChunkStreamer")
	if streamer == null:
		printerr("[winter-test] FAIL: нет узла ChunkStreamer")
		return 1
	var failures: int = 0
	var stats: Dictionary = streamer.call("get_stats")
	if int(stats["chunks"]) != EXPECTED_CHUNKS:
		printerr("[winter-test] FAIL: чанков %d, ожидалось %d" % [int(stats["chunks"]), EXPECTED_CHUNKS])
		failures += 1
	if int(stats["instances"]) < MIN_INSTANCES:
		printerr("[winter-test] FAIL: объектов %d, ожидалось минимум %d" % [int(stats["instances"]), MIN_INSTANCES])
		failures += 1
	if int(stats["mmi"]) < MIN_MMI:
		printerr("[winter-test] FAIL: MultiMesh %d, ожидалось минимум %d" % [int(stats["mmi"]), MIN_MMI])
		failures += 1
	return failures


func _check_lighting_and_snow(biome: Node3D) -> int:
	var failures: int = 0
	var moon := biome.get_node_or_null("Moon") as DirectionalLight3D
	if moon == null:
		printerr("[winter-test] FAIL: нет луны (Moon)")
		failures += 1
	elif not moon.shadow_enabled:
		printerr("[winter-test] FAIL: у луны выключены тени")
		failures += 1
	if biome.get_node_or_null("Snowfall") == null:
		printerr("[winter-test] FAIL: нет снегопада (Snowfall)")
		failures += 1
	return failures
