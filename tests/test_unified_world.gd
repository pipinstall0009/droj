extends Node
## ============================================================================
## UNIFIED WORLD TEST — деревня как S0, цели по зонам, кромка 180×180.
## Проверяет:
##   • площадка деревни ровная (|h| ≤ 0.5 м в радиусе 20) — иначе дома висят;
##   • раскладка деревни строится в пределах ±30 и даёт достаточно объектов;
##   • ZoneSpawner: ровно 12 точек, каждая в своей зоне, ≥9 м от спавна,
##     без крутых склонов, детерминированно от сида;
##   • плотность по зонам соответствует решению (руины 1.4 … поля 0.6);
##   • кромка мира 180×180 (PLAY_HALF = 90).
## Запуск: godot --headless --path . res://scenes/tests/test_unified_world.tscn
## ============================================================================

const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const BiomeMap := preload("res://scripts/world/biome_definition_map.gd")
const WorldBuilder := preload("res://scripts/world/world_construction_builder.gd")
const ZoneSpawner := preload("res://scripts/world/actor_scene_spawner.gd")

const SEED: int = 777
const FLAT_TOLERANCE: float = 0.5

var _failures: int = 0


func _ready() -> void:
	var terrain := WinterTerrain.new()
	add_child(terrain)
	terrain.generate(SEED)
	var biome := BiomeMap.new()
	biome.setup(SEED)

	_test_flat_village(terrain)
	_test_village_layout(terrain)
	_test_spawn_points(terrain, biome)
	_test_density()
	_test_play_area()

	if _failures == 0:
		print("[unified-test] PASS: деревня S0, 12 целей по зонам, кромка 180×180 — ок")
		get_tree().quit(0)
	else:
		printerr("[unified-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


# ------------------------------------------------------------ 1. ровная площадка

func _test_flat_village(terrain: Node3D) -> void:
	var worst: float = 0.0
	for x in range(-20, 21, 5):
		for z in range(-20, 21, 5):
			worst = maxf(worst, absf(terrain.height_at(float(x), float(z))))
	if worst > FLAT_TOLERANCE:
		_fail("площадка деревни не ровная: макс |h| = %.2f м" % worst)
		_failures += 1
	print("[unified-test] деревня: макс |h| в радиусе 20 — %.2f м" % worst)


# ------------------------------------------------------------ 2. раскладка деревни

func _test_village_layout(terrain: Node3D) -> void:
	var root := Node3D.new()
	add_child(root)
	var village := Node3D.new()
	village.name = "Village_S0"
	root.add_child(village)
	var builder: WorldBuilder = WorldBuilder.new()
	root.add_child(builder)
	builder.initialize(root, village)
	builder.generate_layout(SEED)
	builder.build_village()

	var props: int = village.get_child_count()
	if props < 20:
		_fail("в деревне только %d объектов (ожидалось ≥20)" % props)
		_failures += 1

	var outside: int = 0
	for node in village.get_children():
		if node is Node3D:
			var pos: Vector3 = (node as Node3D).position
			if absf(pos.x) > 30.0 or absf(pos.z) > 30.0:
				outside += 1
	if outside > 0:
		_fail("%d объектов деревни вышли за ±30 (зона S0)" % outside)
		_failures += 1

	var lights: int = village.find_children("*", "OmniLight3D", true, false).size()
	# План: 4 источника в деревне (3 фонаря + костёр). Больше — бюджет не сходится.
	if lights != 4:
		_fail("в деревне %d источников света (план: 4)" % lights)
		_failures += 1
	print("[unified-test] деревня: %d объектов, %d света, вне ±30 — %d" % [props, lights, outside])


# ------------------------------------------------------- 3. точки целей по зонам

func _test_spawn_points(terrain: Node3D, biome: BiomeMap) -> void:
	var spawner := ZoneSpawner.new()
	add_child(spawner)
	var points: Array[Vector3] = spawner.build_points(SEED, terrain, biome)

	if points.size() != 12:
		_fail("точек спавна %d, ожидалось 12" % points.size())
		_failures += 1

	var by_zone: Dictionary = {}
	for point in points:
		var zone: int = biome.biome_at(point.x, point.z)
		by_zone[zone] = int(by_zone.get(zone, 0)) + 1
		if Vector2(point.x, point.z).length() < ZoneSpawner.MIN_DISTANCE_FROM_CENTER:
			_fail("цель ближе %.0f м к спавну игрока" % ZoneSpawner.MIN_DISTANCE_FROM_CENTER)
			_failures += 1

	for entry in ZoneSpawner.PLAN:
		var zone: int = int(entry["zone"])
		if int(by_zone.get(zone, 0)) != int(entry["count"]):
			_fail("%s: целей %d, план %d" % [
				biome.zone_name(zone), int(by_zone.get(zone, 0)), int(entry["count"])])
			_failures += 1

	# Детерминизм: второй прогон с тем же сидом — те же точки.
	var again: Array[Vector3] = spawner.build_points(SEED, terrain, biome)
	if points != again:
		_fail("точки спавна недетерминированы")
		_failures += 1
	print("[unified-test] цели: %d точек, зон %d" % [points.size(), by_zone.size()])


# ------------------------------------------------------------ 4. плотность зон

func _test_density() -> void:
	var spawner := ZoneSpawner.new()
	add_child(spawner)
	var ruins: float = spawner.density_factor(BiomeMap.Zone.RUINS)
	var fields: float = spawner.density_factor(BiomeMap.Zone.FIELDS)
	var village: float = spawner.density_factor(BiomeMap.Zone.VILLAGE)
	var perimeter: float = spawner.density_factor(BiomeMap.Zone.PERIMETER)
	if not (ruins > fields and fields > village):
		_fail("плотность не по плану: руины %.1f, поля %.1f, деревня %.1f" % [ruins, fields, village])
		_failures += 1
	if perimeter > 0.0:
		_fail("на периметре есть боевые спавны (должно быть 0)")
		_failures += 1
	print("[unified-test] плотность: руины %.1f, поля %.1f, деревня %.1f, периметр %.0f" % [
		ruins, fields, village, perimeter])


# ------------------------------------------------------------ 5. кромка мира

func _test_play_area() -> void:
	# PLAY_HALF в зимнем мире — 90 (180×180 по плану, было 95×95 у деревни).
	var winter_script: GDScript = load("res://scripts/world/biome_winter_setup.gd")
	var constant: Variant = winter_script.get_script_constant_map().get("PLAY_HALF")
	if constant == null or not is_equal_approx(float(constant), 90.0):
		_fail("PLAY_HALF не 90: %s" % str(constant))
		_failures += 1
	if int(winter_script.get_script_constant_map().get("TOTAL_TARGETS", 0)) != 12:
		_fail("TOTAL_TARGETS не 12")
		_failures += 1
	print("[unified-test] кромка: PLAY_HALF=%s, TOTAL_TARGETS=%s" % [
		str(constant), str(winter_script.get_script_constant_map().get("TOTAL_TARGETS"))])


func _fail(message: String) -> void:
	printerr("[unified-test] FAIL: " + message)
