extends Node
## ============================================================================
## PLAYER MODEL TEST — процедурная модель ГГ.
## Фиксирует: модель собирается кодом (без GLB), части на месте, меч — пивот
## в руке (не null, иначе animate_sword() снова станет no-op), ступни стоят
## на уровне пола (min Y всех мешей ≈ позиции игрока).
## Запуск: godot --headless --path . res://scenes/tests/test_player_model.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const EXPECTED_MIN_PARTS: int = 15
const FEET_TOLERANCE: float = 0.06


func _ready() -> void:
	var player := AdvancedPlayerController.new()
	player.position = Vector3.ZERO
	add_child(player)
	await get_tree().process_frame

	var failures: int = 0
	var model := player.get_node_or_null("_mesh_root/PlayerModel") as Node3D
	if model == null:
		printerr("[player-model-test] FAIL: нет узла PlayerModel под _mesh_root")
		_finish(1)
		return

	if model.get_child_count() < EXPECTED_MIN_PARTS:
		printerr("[player-model-test] FAIL: частей модели %d, ожидалось минимум %d" % [
			model.get_child_count(), EXPECTED_MIN_PARTS,
		])
		failures += 1

	var sword := model.get_node_or_null("Sword")
	if sword == null:
		printerr("[player-model-test] FAIL: нет узла Sword (animate_sword снова no-op)")
		failures += 1
	if player.get("_sword") == null:
		printerr("[player-model-test] FAIL: _sword не привязан к пивоту меча")
		failures += 1

	var min_y: float = _model_min_y(model)
	# Сцена теста без пола: игрок падает, поэтому ступни сверяем с его
	# текущей высотой, а не с мировым нулём. Инвариант: низ модели
	# совпадает с уровнем корпуса (CharacterBody3D), т.е. ступни «на земле».
	var feet_offset: float = min_y - player.global_position.y
	if absf(feet_offset) > FEET_TOLERANCE:
		printerr("[player-model-test] FAIL: ступни смещены от корпуса на %.3f м" % feet_offset)
		failures += 1

	if failures == 0:
		print("[player-model-test] PASS: %d частей, меч привязан, ступни на уровне корпуса (%.3f)" % [
			model.get_child_count(), feet_offset,
		])
	_finish(failures)


func _finish(failures: int) -> void:
	get_tree().quit(0 if failures == 0 else 1)


## Нижняя точка всех мешей модели в мировых координатах.
func _model_min_y(model: Node3D) -> float:
	var min_y: float = INF
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var aabb := mi.get_aabb()
		for i in 8:
			var point: Vector3 = mi.global_transform * aabb.get_endpoint(i)
			min_y = minf(min_y, point.y)
	return min_y
