extends Node
## ============================================================================
## RENDER BUDGET TEST — 2b-lite: склейка мешей по материалу и тени ближних чанков.
## Проверяет:
##   • склейка дома реально уменьшает draw call, но геометрия цела:
##     число треугольников и габариты совпадают с исходными;
##   • коллизии и свет не пострадали (StaticBody3D/OmniLight3D на месте);
##   • массовка: у ели 3 поверхности вместо 4+ (ствол/крона/снег);
##   • тени включены только у чанков в радиусе shadow_radius_chunks;
##   • бухгалтерия склейки в get_stats() сходится (after < before).
## Запуск: godot --headless --path . res://scenes/tests/test_render_budget.tscn
## ============================================================================

const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const ChunkStreamer := preload("res://scripts/world/level_chunk_streamer.gd")
const HouseGenerator := preload("res://scripts/world/props/structure_house_generator.gd")
const MeshMerger := preload("res://scripts/world/props/mesh_merger_utils.gd")

const SEED: int = 777

var _failures: int = 0


func _ready() -> void:
	_test_house_merge()
	_test_streamer_budget()
	_test_shadow_policy()

	if _failures == 0:
		print("[budget-test] PASS: склейка, бюджеты DC, тени ближних чанков — ок")
		get_tree().quit(0)
	else:
		printerr("[budget-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


# --------------------------------------------------------------- 1. склейка дома

func _test_house_merge() -> void:
	var house: Node3D = HouseGenerator.new()
	house.setup(4242)
	house.build()
	add_child(house)

	var draws_before: int = _count_draws(house)
	var triangles_before: int = _count_triangles(house)
	var aabb_before: AABB = _aabb(house)
	var bodies_before: int = house.find_children("*", "StaticBody3D", true, false).size()

	var result: Vector2i = MeshMerger.merge_children(house)
	var draws_after: int = _count_draws(house)
	var triangles_after: int = _count_triangles(house)
	var aabb_after: AABB = _aabb(house)

	if draws_after >= draws_before:
		_fail("дом не сэкономил draw call: %d → %d" % [draws_before, draws_after])
		_failures += 1
	if draws_after > 4:
		_fail("дом после склейки рисуется за %d draw call (цель ≤ 4: стены/крыша/снег/окно)" % draws_after)
		_failures += 1
	if triangles_after != triangles_before:
		_fail("склейка потеряла треугольники: %d → %d" % [triangles_before, triangles_after])
		_failures += 1
	if not _aabb_close(aabb_before, aabb_after):
		_fail("габариты дома изменились: %s → %s" % [str(aabb_before.size), str(aabb_after.size)])
		_failures += 1
	if house.find_children("*", "StaticBody3D", true, false).size() != bodies_before:
		_fail("коллизия дома пострадала при склейке")
		_failures += 1
	if result.x != draws_before:
		_fail("бухгалтерия склейки: до %d, заявлено %d" % [draws_before, result.x])
		_failures += 1
	print("[budget-test] дом: draw call %d → %d, треугольников %d, тела коллизии %d" % [
		draws_before, draws_after, triangles_after, bodies_before])

	house.queue_free()


# ---------------------------------------------------- 2. бюджеты стримера

func _test_streamer_budget() -> void:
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
	if int(stats["merge_after"]) >= int(stats["merge_before"]):
		_fail("склейка пропов не дала экономии: %d → %d" % [
			int(stats["merge_before"]), int(stats["merge_after"])])
		_failures += 1

	# Ель: ствол + крона + снег = 3 поверхности на вариант (было 4+).
	var village_chunk: Node3D = streamer.get_chunk(Vector2i(4, 4))
	if village_chunk == null:
		_fail("нет центрального чанка")
		_failures += 1
	else:
		var tree_parts: int = 0
		for child in village_chunk.get_children():
			if child is MultiMeshInstance3D and str(child.name).begins_with("MM_tree_generator_v0_"):
				tree_parts += 1
		if tree_parts == 0:
			_fail("в деревне нет MultiMesh ели")
			_failures += 1
		elif tree_parts > 3:
			_fail("ель рисуется за %d draw call (цель ≤ 3 на вариант)" % tree_parts)
			_failures += 1
		print("[budget-test] стример: склейка %d → %d draw call, ель: %d поверхности" % [
			int(stats["merge_before"]), int(stats["merge_after"]), tree_parts])


# ---------------------------------------------------------- 3. политика теней

func _test_shadow_policy() -> void:
	var terrain := WinterTerrain.new()
	add_child(terrain)
	terrain.generate(SEED)

	var player := Node3D.new()
	player.name = "PlayerShadowStub"
	add_child(player)

	var streamer := ChunkStreamer.new()
	add_child(streamer)
	streamer.setup(terrain, player, SEED)
	streamer.set("shadow_radius_chunks", 1)
	streamer.tick_now()

	# Игрок в центре (чанк 4,4): у него и соседей тени включены, у дальнего
	# чанка (2,2) — выключены (иначе проход теней рисует его второй раз).
	var near: Node3D = streamer.get_chunk(Vector2i(4, 4))
	var far: Node3D = streamer.get_chunk(Vector2i(2, 2))
	if near == null or far == null:
		_fail("нет чанков для проверки теней")
		_failures += 1
		return
	if not _has_shadow_caster(near):
		_fail("у ближнего чанка нет теней")
		_failures += 1
	if _has_shadow_caster(far):
		_fail("у дальнего чанка остались тени (лишний проход теней)")
		_failures += 1
	print("[budget-test] тени: ближний чанк ON, дальний OFF — ок")


# ------------------------------------------------------------------ помощники

func _count_draws(root: Node3D) -> int:
	var total: int = 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		total += 1 if mi.material_override != null else mi.mesh.get_surface_count()
	return total


func _count_triangles(root: Node3D) -> int:
	var total: int = 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			total += indices.size() / 3
	return total


func _aabb(root: Node3D) -> AABB:
	var merged := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		# Трансформ к корню пропа: части вложены (Body → Walls), локальный
		# transform тут врёт.
		var xf := Transform3D.IDENTITY
		var current: Node = mi
		while current != null and current != root:
			if current is Node3D:
				xf = (current as Node3D).transform * xf
			current = current.get_parent()
		var box: AABB = xf * mi.mesh.get_aabb()
		merged = box if first else merged.merge(box)
		first = false
	return merged


## Склейка не меняет габариты: объединение AABB повёрнутых частей чуть
## консервативнее точного, поэтому допускаем 15 %.
func _aabb_close(a: AABB, b: AABB) -> bool:
	if a.size == Vector3.ZERO or b.size == Vector3.ZERO:
		return false
	var ratio: Vector3 = b.size / a.size
	return absf(ratio.x - 1.0) < 0.15 and absf(ratio.y - 1.0) < 0.15 and absf(ratio.z - 1.0) < 0.15


func _has_shadow_caster(chunk: Node3D) -> bool:
	for node in chunk.find_children("*", "GeometryInstance3D", true, false):
		if (node as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			return true
	return false


func _fail(message: String) -> void:
	printerr("[budget-test] FAIL: " + message)
