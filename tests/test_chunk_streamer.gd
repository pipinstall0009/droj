extends Node
## ============================================================================
## CHUNK STREAMER TEST — чанки вокруг игрока, гистерезис, детерминизм, батчинг.
## Проверяет:
##   • 5×5 чанков вокруг игрока (25), объектов и MultiMesh достаточно;
##   • гистерезис: после сдвига на чанк дальние чанки освобождены, счёт 25;
##   • детерминизм: два стримера с одним сидом дают идентичный чанк;
##   • освобождение чанков не оставляет мусора в статистике.
## Запуск: godot --headless --path . res://scenes/tests/test_chunk_streamer.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const ChunkStreamer := preload("res://scripts/world/level_chunk_streamer.gd")

const SEED: int = 777
const EXPECTED_CHUNKS: int = 25      # 5×5 вокруг игрока
## Порог ниже прежнего 400 осознанно: после BiomeMap 16 из 25 чанков вокруг
## центра — периметр (план: только силуэты, 6 объектов), плотные зоны дают
## ~200 объектов. Фактически 296 — порог с запасом ~18 %.
const MIN_INSTANCES: int = 250
const MIN_MMI: int = 25


func _ready() -> void:
	var failures: int = 0

	var terrain := WinterTerrain.new()
	add_child(terrain)
	terrain.generate(SEED)

	var player := Node3D.new()
	player.name = "PlayerStub"
	add_child(player)

	var streamer := ChunkStreamer.new()
	add_child(streamer)
	streamer.setup(terrain, player, SEED)
	streamer.tick_now()

	var stats: Dictionary = streamer.get_stats()
	if int(stats["chunks"]) != EXPECTED_CHUNKS:
		_fail("чанков %d, ожидалось %d" % [int(stats["chunks"]), EXPECTED_CHUNKS])
		failures += 1
	if int(stats["instances"]) < MIN_INSTANCES:
		_fail("объектов %d, ожидалось минимум %d" % [int(stats["instances"]), MIN_INSTANCES])
		failures += 1
	if int(stats["mmi"]) < MIN_MMI:
		_fail("MultiMesh %d, ожидалось минимум %d" % [int(stats["mmi"]), MIN_MMI])
		failures += 1

	# --- Гистерезис: сдвиг ровно на чанк. Чанк (2,4) на границе удаления
	# (расстояние 3 ≤ despawn-радиуса) должен ЖИТЬ — иначе чанки мигают.
	player.position = Vector3(56.0, 0.0, 0.0)
	streamer.tick_now()
	if streamer.get_chunk(Vector2i(2, 4)) == null:
		_fail("гистерезис не работает: чанк (2,4) удалён на границе")
		failures += 1

	# --- Сдвиг на три чанка: тот же чанк (2,4) обязан освободиться.
	player.position = Vector3(168.0, 0.0, 0.0)
	streamer.tick_now()
	if streamer.get_chunk(Vector2i(2, 4)) != null:
		_fail("чанк (2,4) не освободился при удалении (утечка узлов)")
		failures += 1
	var count_far: int = int(streamer.get_stats()["chunks"])
	if count_far < 15 or count_far > 49:
		_fail("подозрительное число чанков после ухода: %d" % count_far)
		failures += 1

	# --- Детерминизм: второй стример с тем же сидом — тот же чанк (4,4).
	var player2 := Node3D.new()
	player2.name = "PlayerStub2"
	add_child(player2)
	var streamer2 := ChunkStreamer.new()
	add_child(streamer2)
	streamer2.setup(terrain, player2, SEED)
	streamer2.tick_now()

	var sig_a := _chunk_signature(streamer.get_chunk(Vector2i(4, 4)))
	var sig_b := _chunk_signature(streamer2.get_chunk(Vector2i(4, 4)))
	if sig_a.is_empty():
		_fail("чанк (4,4) отсутствует")
		failures += 1
	elif sig_a != sig_b:
		_fail("один сид дал разные чанки (детерминизм нарушен)")
		var parts_a := PackedStringArray()
		var parts_b := PackedStringArray()
		_collect(streamer.get_chunk(Vector2i(4, 4)), parts_a)
		_collect(streamer2.get_chunk(Vector2i(4, 4)), parts_b)
		for i in mini(parts_a.size(), parts_b.size()):
			if parts_a[i] != parts_b[i]:
				printerr("[chunk-test] DIFF #%d:\n  A=%s\n  B=%s" % [i, parts_a[i], parts_b[i]])
				break
		failures += 1

	if failures == 0:
		print("[chunk-test] PASS: 25 чанков, гистерезис, детерминизм, MultiMesh (%d) — ок" % int(stats["mmi"]))
		get_tree().quit(0)
	else:
		printerr("[chunk-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


## Сигнатура чанка: трансформы инстансов MultiMesh и уникальных узлов.
func _chunk_signature(chunk: Node) -> String:
	if chunk == null:
		return ""
	var parts := PackedStringArray()
	_collect(chunk, parts)
	return "|".join(parts)


func _collect(node: Node, parts: PackedStringArray) -> void:
	if node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		parts.append("MMI:%s:%d" % [mmi.name, mmi.multimesh.instance_count])
		for i in mmi.multimesh.instance_count:
			parts.append(str(mmi.multimesh.get_instance_transform(i)))
	elif node is MeshInstance3D:
		parts.append("MI:%s:%s" % [node.name, str((node as MeshInstance3D).transform)])
	elif node is Node3D:
		parts.append("N:%s:%s" % [node.name, str((node as Node3D).transform)])
	for child in node.get_children():
		_collect(child, parts)


func _fail(message: String) -> void:
	printerr("[chunk-test] FAIL: " + message)
