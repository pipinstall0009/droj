extends Node
## ============================================================================
## ZONE PROPS TEST — часть 2: генераторы зон, наполнение чанков, бюджеты, ориентиры.
## Проверяет:
##   • детерминизм каждого нового генератора (один сид → один объект);
##   • в чанке своей зоны реально есть её объекты (руины/болото/поля/лес/ущелье);
##   • draw call чанка зоны не выходит за бюджет плана (руины 80, болото 70,
##     поля 60, лес 80, ущелье 70);
##   • ориентиры: 6 штук по координатам плана, с коллизиями, детерминированы;
##   • генераторы склейко-совместимы: ≤ 3 материалов на объект (2–3 draw call).
## Запуск: godot --headless --path . res://scenes/tests/test_zone_props.tscn
## ============================================================================

const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const ChunkStreamer := preload("res://scripts/world/level_chunk_streamer.gd")
const ZoneLandmarks := preload("res://scripts/world/landmark_zone_placement.gd")

const RuinColumn := preload("res://scripts/world/props/zones/zone_ruin_column_definition.gd")
const RuinRubble := preload("res://scripts/world/props/zones/zone_ruin_rubble_definition.gd")
const RuinArch := preload("res://scripts/world/props/zones/zone_ruin_arch_definition.gd")
const RuinTower := preload("res://scripts/world/props/zones/zone_ruin_tower_definition.gd")
const SwampReeds := preload("res://scripts/world/props/zones/zone_swamp_reeds_definition.gd")
const SwampSnag := preload("res://scripts/world/props/zones/zone_swamp_snag_definition.gd")
const SwampPuddle := preload("res://scripts/world/props/zones/zone_swamp_puddle_definition.gd")
const SwampMist := preload("res://scripts/world/props/zones/zone_swamp_mist_definition.gd")
const SwampBoardwalk := preload("res://scripts/world/props/zones/zone_swamp_boardwalk_definition.gd")
const SwampAltar := preload("res://scripts/world/props/zones/zone_swamp_altar_definition.gd")
const FieldGrass := preload("res://scripts/world/props/zones/zone_grass_definition.gd")
const FieldFence := preload("res://scripts/world/props/zones/zone_fence_definition.gd")
const FieldBeacon := preload("res://scripts/world/props/zones/zone_beacon_definition.gd")
const ForestOak := preload("res://scripts/world/props/zones/zone_forest_oak_definition.gd")
const ForestLog := preload("res://scripts/world/props/zones/zone_forest_log_definition.gd")
const ForestWindfall := preload("res://scripts/world/props/zones/zone_forest_windfall_definition.gd")
const GorgeBoulder := preload("res://scripts/world/props/zones/zone_gorge_boulder_definition.gd")
const GorgeArch := preload("res://scripts/world/props/zones/zone_gorge_arch_definition.gd")

const SEED: int = 777

## Зона → позиция игрока (центр зоны по плану), ожидаемый префикс массовки,
## ожидаемый уникальный тип (номер в UNIQUE_TYPES) и бюджет DC на чанк.
const ZONES: Array[Dictionary] = [
	{ "name": "ruins", "pos": Vector3(70, 0, 5), "mass": "MM_z_ruin_column",
		"unique": "Prop_4_", "budget": 80 },
	{ "name": "swamp", "pos": Vector3(5, 0, 72), "mass": "MM_z_swamp_reeds",
		"unique": "Prop_5_", "budget": 70 },
	{ "name": "fields", "pos": Vector3(-70, 0, -5), "mass": "MM_z_field_grass",
		"unique": "Prop_8_", "budget": 60 },
	{ "name": "forest", "pos": Vector3(0, 0, -72), "mass": "MM_z_forest_oak",
		"unique": "Prop_6_", "budget": 80 },
	{ "name": "gorge", "pos": Vector3(-65, 0, -65), "mass": "MM_z_gorge_boulder",
		"unique": "", "budget": 70 },
]

var _failures: int = 0


func _ready() -> void:
	_test_generator_determinism()
	_test_zone_content_and_budget()
	_test_landmarks()

	if _failures == 0:
		print("[zone-test] PASS: генераторы, наполнение зон, бюджеты DC, ориентиры — ок")
		get_tree().quit(0)
	else:
		printerr("[zone-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


# ------------------------------------------------------- 1. детерминизм

func _test_generator_determinism() -> void:
	var scripts: Array = [
		RuinColumn, RuinRubble, RuinArch, RuinTower,
		SwampReeds, SwampSnag, SwampPuddle, SwampMist, SwampBoardwalk, SwampAltar,
		FieldGrass, FieldFence, FieldBeacon,
		ForestOak, ForestLog, ForestWindfall,
		GorgeBoulder, GorgeArch,
	]
	for script in scripts:
		var a: Node3D = script.new()
		a.setup(4242)
		a.build()
		var b: Node3D = script.new()
		b.setup(4242)
		b.build()
		var sig_a: String = _signature(a)
		var sig_b: String = _signature(b)
		if sig_a.is_empty() or sig_a != sig_b:
			_fail("генератор %s недетерминирован: %s" % [
				script.resource_path.get_file(), _first_diff(sig_a, sig_b)])
			_failures += 1
		# Склейко-совместимость: максимум три РАЗНЫХ цвета (эквивалентность —
		# как в MeshMerger: albedo+emission; roughness рандомится и не в счёт).
		var materials: int = _count_materials(a)
		if materials > 3:
			_fail("%s: %d разных цветов (лимит 3)" % [script.resource_path.get_file(), materials])
			_failures += 1
		a.free()
		b.free()


# ------------------------------------------------ 2. зоны: контент и бюджет

func _test_zone_content_and_budget() -> void:
	var terrain := WinterTerrain.new()
	add_child(terrain)
	terrain.generate(SEED)

	for zone in ZONES:
		var player := Node3D.new()
		player.name = "Player_%s" % zone["name"]
		player.position = zone["pos"]
		add_child(player)

		var streamer := ChunkStreamer.new()
		add_child(streamer)
		streamer.setup(terrain, player, SEED)
		streamer.tick_now()

		var cell: Vector2i = _chunk_of(zone["pos"])
		var chunk: Node3D = streamer.get_chunk(cell)
		if chunk == null:
			_fail("%s: нет чанка %s" % [zone["name"], str(cell)])
			_failures += 1
			continue

		var has_mass: bool = false
		var has_unique: bool = false
		for child in chunk.get_children():
			if child is MultiMeshInstance3D and str(child.name).begins_with(zone["mass"]):
				has_mass = true
			if zone["unique"] != "" and str(child.name).begins_with(zone["unique"]):
				has_unique = true
		if not has_mass:
			_fail("%s: в чанке нет массовки %s" % [zone["name"], zone["mass"]])
			_failures += 1
		if zone["unique"] != "" and not has_unique:
			_fail("%s: в чанке нет уникального %s" % [zone["name"], zone["unique"]])
			_failures += 1

		var draws: int = _count_draws(chunk)
		if draws > int(zone["budget"]):
			_fail("%s: %d draw call в чанке (бюджет %d)" % [zone["name"], draws, int(zone["budget"])])
			_failures += 1
		print("[zone-test] %-6s чанк %s: %d DC (бюджет %d)" % [
			zone["name"], str(cell), draws, int(zone["budget"])])

		streamer.queue_free()
		player.queue_free()


# ------------------------------------------------------------ 3. ориентиры

func _test_landmarks() -> void:
	var terrain := WinterTerrain.new()
	add_child(terrain)
	terrain.generate(SEED)

	var landmarks := ZoneLandmarks.new()
	add_child(landmarks)
	landmarks.build(SEED, terrain)

	var expected: Array = ZoneLandmarks.SPOTS
	var children := landmarks.get_children()
	if children.size() != expected.size():
		_fail("ориентиров %d, ожидалось %d" % [children.size(), expected.size()])
		_failures += 1

	var bodies: int = 0
	for child in children:
		bodies += child.find_children("*", "StaticBody3D", true, false).size()
	# Коллизии: дуб, башня, алтарь, маяк, арка = 5 ориентиров минимум с телом.
	if bodies < 5:
		_fail("у ориентиров только %d тел коллизии (ожидалось ≥5)" % bodies)
		_failures += 1

	# Детерминизм: второй набор с тем же сидом — идентичное содержимое.
	# Сравниваем ДЕТЕЙ: корень второго набора Godot переименует (ZoneLandmarks2) —
	# это артефакт теста, а не недетерминизм генерации.
	var second := ZoneLandmarks.new()
	add_child(second)
	second.build(SEED, terrain)
	if _signature_children(landmarks) != _signature_children(second):
		_fail("ориентиры недетерминированы: %s" % _first_diff(
			_signature_children(landmarks), _signature_children(second)))
		_failures += 1

	print("[zone-test] ориентиры: %d узлов, %d тел коллизии" % [children.size(), bodies])


# ------------------------------------------------------------------ помощники

func _chunk_of(pos: Vector3) -> Vector2i:
	var half: float = 250.0
	return Vector2i(
		floori((pos.x + half) / 56.0),
		floori((pos.z + half) / 56.0)
	)


func _signature(root: Node) -> String:
	var parts := PackedStringArray()
	_collect(root, parts)
	return "|".join(parts)


## Подпись только содержимого (без имени самого контейнера).
func _signature_children(root: Node) -> String:
	var parts := PackedStringArray()
	for child in root.get_children():
		_collect(child, parts)
	return "|".join(parts)


func _collect(node: Node, parts: PackedStringArray) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		parts.append("MI:%s:%s:%d" % [node.name, str(mi.transform),
			mi.mesh.get_surface_count() if mi.mesh != null else 0])
	elif node is StaticBody3D:
		parts.append("SB:%s" % node.name)
	elif node is Node3D:
		parts.append("N:%s:%s" % [node.name, str((node as Node3D).transform)])
	for child in node.get_children():
		_collect(child, parts)


func _count_materials(root: Node) -> int:
	var keys: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var material: Variant = mi.material_override
		if material is StandardMaterial3D:
			var m := material as StandardMaterial3D
			var key: String = "%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|%.2f" % [
				m.albedo_color.r, m.albedo_color.g, m.albedo_color.b,
				m.emission.r, m.emission.g, m.emission.b,
				m.emission_energy_multiplier,
			]
			keys[key] = true
		elif material != null:
			keys[str(material.get_instance_id())] = true
	return keys.size()


## Первое расхождение двух подписей — без него отчёт «недетерминирован» бесполезен.
func _first_diff(a: String, b: String) -> String:
	var parts_a: PackedStringArray = a.split("|")
	var parts_b: PackedStringArray = b.split("|")
	for i in mini(parts_a.size(), parts_b.size()):
		if parts_a[i] != parts_b[i]:
			return "#%d A=%s B=%s" % [i, parts_a[i], parts_b[i]]
	return "размер %d vs %d" % [parts_a.size(), parts_b.size()]


func _count_draws(chunk: Node) -> int:
	var total: int = 0
	for child in chunk.get_children():
		if child is MultiMeshInstance3D:
			total += 1
		elif child is MeshInstance3D:
			var mi := child as MeshInstance3D
			total += 1 if mi.material_override != null else (
				mi.mesh.get_surface_count() if mi.mesh != null else 0)
		else:
			for mi in child.find_children("*", "MeshInstance3D", true, false):
				var mesh := (mi as MeshInstance3D)
				total += 1 if mesh.material_override != null else (
					mesh.mesh.get_surface_count() if mesh.mesh != null else 0)
	return total


func _fail(message: String) -> void:
	printerr("[zone-test] FAIL: " + message)
