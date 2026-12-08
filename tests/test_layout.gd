extends Node
## ============================================================================
## LAYOUT TEST — процедурная раскладка локации.
## Фиксирует инварианты generate_layout(): для набора сидов мир всегда
## собирается корректно — 8 точек спавна врагов, все на кольце
## [ENEMY_SPAWN_MIN_RADIUS, ENEMY_SPAWN_MAX_RADIUS], не ближе
## ENEMY_SPAWN_SEPARATION друг к другу. Плюс детерминизм: один сид — одна
## раскладка (тесты мира полагаются на это).
## Запуск: godot --headless --path . res://scenes/tests/test_layout.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const SEEDS: Array[int] = [1, 2, 3, 12345, 99999]
const EPS: float = 0.01


func _ready() -> void:
	var failures: int = 0
	for seed_value in SEEDS:
		failures += _check_seed(seed_value)
	failures += _check_determinism()
	if failures == 0:
		print("[layout-test] PASS: %d сидов, спавны на кольце и не пересекаются" % SEEDS.size())
		get_tree().quit(0)
	else:
		printerr("[layout-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


func _check_seed(seed_value: int) -> int:
	var builder := WorldBuilder.new()
	builder.generate_layout(seed_value)
	var failures: int = 0
	var spawns: Array[Vector3] = builder.get_enemy_spawn_points()
	if spawns.size() != VillageLayout.ENEMY_SPAWN_COUNT:
		printerr("[layout-test] seed %d: точек спавна %d, ожидалось %d" % [
			seed_value, spawns.size(), VillageLayout.ENEMY_SPAWN_COUNT,
		])
		failures += 1
	for i in spawns.size():
		var flat := Vector2(spawns[i].x, spawns[i].z)
		if flat.length() < VillageLayout.ENEMY_SPAWN_MIN_RADIUS - EPS \
				or flat.length() > VillageLayout.ENEMY_SPAWN_MAX_RADIUS + EPS:
			printerr("[layout-test] seed %d: спавн %d вне кольца (r=%.2f)" % [
				seed_value, i, flat.length(),
			])
			failures += 1
		for j in range(i + 1, spawns.size()):
			var distance: float = flat.distance_to(Vector2(spawns[j].x, spawns[j].z))
			if distance < VillageLayout.ENEMY_SPAWN_SEPARATION - EPS:
				printerr("[layout-test] seed %d: спавны %d и %d ближе %.2f м (%.2f)" % [
					seed_value, i, j, VillageLayout.ENEMY_SPAWN_SEPARATION, distance,
				])
				failures += 1
	builder.free()
	return failures


func _check_determinism() -> int:
	var first: Array[Vector3] = _layout_spawns(777)
	var second: Array[Vector3] = _layout_spawns(777)
	if first.size() == second.size() and first == second:
		return 0
	printerr("[layout-test] FAIL: один сид дал разные раскладки")
	return 1


func _layout_spawns(seed_value: int) -> Array[Vector3]:
	var builder := WorldBuilder.new()
	builder.generate_layout(seed_value)
	var spawns: Array[Vector3] = builder.get_enemy_spawn_points()
	builder.free()
	return spawns
