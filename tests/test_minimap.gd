extends Node
## ============================================================================
## MINIMAP TEST — регрессия «мёртвой миникарты».
## История: MinimapRadar рисовал на самом Control без размера — get_rect()
## возвращал (0,0,0,0), точки врагов не проходили проверку радиуса, а
## треугольник игрока рисовался в углу (0,0) экрана. Тест фиксирует инварианты:
##   1. Control радара имеет размер RADAR_SIZE и стоит в правом верхнем углу.
##   2. Маппинг мировых координат: центр радара = 0 м, край = MAX_RADIUS.
## Запуск: godot --headless --path . res://scenes/tests/test_minimap.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================


func _ready() -> void:
	var failures: int = 0
	failures += await _test_control_sized_and_placed()
	failures += _test_mapping()
	if failures == 0:
		print("[minimap-test] PASS: control sized/placed, mapping correct")
		get_tree().quit(0)
	else:
		printerr("[minimap-test] FAILED: проблем — %d" % failures)
		get_tree().quit(1)


## Control радара обязан получить размер RADAR_SIZE (иначе радар «мёртвый»).
func _test_control_sized_and_placed() -> int:
	var minimap: MinimapRadar = MinimapRadar.new()
	add_child(minimap)
	await get_tree().process_frame
	var size_ok: bool = minimap.size == MinimapRadar.RADAR_SIZE
	var expected_x: float = get_viewport().get_visible_rect().size.x \
		- MinimapRadar.RADAR_SIZE.x - MinimapRadar.RADAR_MARGIN.x
	var placed_ok: bool = is_equal_approx(minimap.position.x, expected_x) \
		and minimap.position.y >= 0.0
	var got_size: Vector2 = minimap.size
	var got_pos: Vector2 = minimap.position
	minimap.queue_free()
	if size_ok and placed_ok:
		print("minimap control: size=%s pos=%s OK" % [got_size, got_pos])
		return 0
	printerr("minimap control: size=%s (ожидался %s), pos=%s (ожидался x=%.1f)" % [
		got_size, MinimapRadar.RADAR_SIZE, got_pos, expected_x,
	])
	return 1


## Маппинг мирового смещения в пиксели радара: 0 м → центр, MAX_RADIUS → край.
func _test_mapping() -> int:
	var failures: int = 0
	var center: Vector2 = MinimapRadar.RADAR_SIZE / 2.0
	var cases := [
		{ "offset": Vector3.ZERO, "expected": center },
		{ "offset": Vector3(30.0, 0.0, 0.0), "expected": Vector2(180.0, 90.0) },
		{ "offset": Vector3(-30.0, 0.0, 0.0), "expected": Vector2(0.0, 90.0) },
		{ "offset": Vector3(0.0, 5.0, 30.0), "expected": Vector2(90.0, 180.0) },
	]
	for case in cases:
		var got: Vector2 = MinimapRadar.world_offset_to_radar_px(case["offset"])
		if not got.is_equal_approx(case["expected"]):
			printerr("world_offset_to_radar_px(%s) = %s, ожидалось %s" % [
				case["offset"], got, case["expected"],
			])
			failures += 1
	if failures == 0:
		print("minimap mapping: 4 cases OK")
	return failures
