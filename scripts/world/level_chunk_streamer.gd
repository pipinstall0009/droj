extends Node3D
## ============================================================================
## CHUNK STREAMER — потоковая подгрузка процедурных чанков вокруг игрока.
## Часть 2 из 3: чанки + MultiMesh. Свет/туман — часть 3.
##
## Решения и их обоснование:
##   • Это УЗЕЛ СЦЕНЫ, а не autoload: стримеру нужны рельеф и игрок конкретной
##     сцены; autoload переживал бы смену сцен и требовал бы пересоздания,
##     а в тестах его пришлось бы глушить вручную.
##   • Чанк 56 м: 9×9 чанков на мир 500 м; вокруг игрока 5×5 = 25 чанков.
##   • Сид чанка = hash(мир, cx, cz) — мир полностью воспроизводим из одного
##     числа; каждый объект получает свой сид от общего rng чанка.
##   • Гистерезис: спавн в радиусе 2 чанков, удаление дальше 3 — на границе
##     чанки не мигают.
##   • Генерация размазана по кадрам бюджетом (по умолчанию 3 мс): создание
##     узлов и материалов обязано идти в главном потоке, поэтому не Thread,
##     а очередь «ближайшие первыми» + бюджет на кадр.
##   • Массовые типы (ели, камни) — MultiMesh по типу НА ЧАНК: жизненный цикл
##     чанка простой (спавн/даун = create/free), без склейки между чанками;
##     25 чанков × 6 MultiMesh = ~150 draw calls на массовку — приемлемо.
##   • Вариация цвета в MultiMesh — 3 готовых меш-варианта на тип (разные
##     сиды → разные цвета/формы), без кастомного шейдера INSTANCE_CUSTOM:
##     плоские цвета палитры и так работают, шейдер дал бы лишний риск.
## ============================================================================

const TreeGenerator := preload("res://scripts/world/props/structure_tree_generator.gd")
const HouseGenerator := preload("res://scripts/world/props/structure_house_generator.gd")
const RockGenerator := preload("res://scripts/world/props/structure_rock_generator.gd")
const CrateGenerator := preload("res://scripts/world/props/structure_crate_generator.gd")
const CampfireGenerator := preload("res://scripts/world/props/campfire_generator.gd")
const LanternGenerator := preload("res://scripts/world/props/structure_lantern_generator.gd")
const Palette := preload("res://scripts/world/props/palette.gd")
const BiomeMap := preload("res://scripts/world/biome_definition_map.gd")
const MeshMerger := preload("res://scripts/world/props/mesh_merger_utils.gd")
## Генераторы зон (часть 2).
const RuinColumn := preload("res://scripts/world/props/zones/zone_ruin_column_definition.gd")
const RuinRubble := preload("res://scripts/world/props/zones/zone_ruin_rubble_definition.gd")
const RuinArch := preload("res://scripts/world/props/zones/zone_ruin_arch_definition.gd")
const SwampReeds := preload("res://scripts/world/props/zones/zone_swamp_reeds_definition.gd")
const SwampSnag := preload("res://scripts/world/props/zones/zone_swamp_snag_definition.gd")
const SwampPuddle := preload("res://scripts/world/props/zones/zone_swamp_puddle_definition.gd")
const SwampMist := preload("res://scripts/world/props/zones/zone_swamp_mist_definition.gd")
const SwampBoardwalk := preload("res://scripts/world/props/zones/zone_swamp_boardwalk_definition.gd")
const FieldGrass := preload("res://scripts/world/props/zones/zone_grass_definition.gd")
const FieldFence := preload("res://scripts/world/props/zones/zone_fence_definition.gd")
const ForestOak := preload("res://scripts/world/props/zones/zone_forest_oak_definition.gd")
const ForestLog := preload("res://scripts/world/props/zones/zone_forest_log_definition.gd")
const ForestWindfall := preload("res://scripts/world/props/zones/zone_forest_windfall_definition.gd")
const GorgeBoulder := preload("res://scripts/world/props/zones/zone_gorge_boulder_definition.gd")

const WORLD_SIZE: float = 500.0

## Массовые типы: батчатся в MultiMesh (по одному MMI на часть на вариант).
## Количество берётся из профиля биома чанка по ключу "key" (0 — тип не спавнится).
## "id" — стабильное короткое имя для узла MultiMeshInstance3D. Оно НЕ выводится
## из имени файла: переименование скрипта не должно ломать имена узлов и тесты
## (test_render_budget ждёт MM_tree_generator_v0_*, test_zone_props — MM_z_*).
const MASS_TYPES: Array[Dictionary] = [
	{ "script": TreeGenerator, "key": "trees", "id": "tree_generator" },
	{ "script": RockGenerator, "key": "rocks", "id": "rock_generator" },
	{ "script": RuinColumn, "key": "columns", "id": "z_ruin_column" },
	{ "script": RuinRubble, "key": "rubble", "id": "z_ruin_rubble" },
	{ "script": SwampReeds, "key": "reeds", "id": "z_swamp_reeds" },
	{ "script": SwampSnag, "key": "snags", "id": "z_swamp_snag" },
	{ "script": SwampPuddle, "key": "puddles", "id": "z_swamp_puddle" },
	{ "script": SwampMist, "key": "mist", "id": "z_swamp_mist" },
	{ "script": FieldGrass, "key": "grass", "id": "z_field_grass" },
	{ "script": ForestOak, "key": "oaks", "id": "z_forest_oak" },
	{ "script": GorgeBoulder, "key": "boulders", "id": "z_gorge_boulder" },
]
## Уникальные типы: отдельные инстансы из того же сида чанка.
const UNIQUE_TYPES: Array[Dictionary] = [
	{ "script": HouseGenerator, "key": "houses" },
	{ "script": CampfireGenerator, "key": "campfires" },
	{ "script": CrateGenerator, "key": "crates" },
	{ "script": LanternGenerator, "key": "lanterns" },
	{ "script": RuinArch, "key": "arches" },
	{ "script": SwampBoardwalk, "key": "boardwalks" },
	{ "script": ForestLog, "key": "logs" },
	{ "script": ForestWindfall, "key": "windfall" },
	{ "script": FieldFence, "key": "fences" },
]

## Сетка занятости внутри чанка: одна ячейка — один объект.
const GRID_CELLS: int = 7          # 7×7 ячеек по 8 м в чанке 56 м

var world_seed: int = 0
@export var chunk_size: float = 56.0
## Радиус спавна в чанках (2 → 5×5 вокруг игрока).
@export var spawn_radius_chunks: int = 2
## Радиус удаления в чанках (гистерезис: строго больше радиуса спавна).
@export var despawn_radius_chunks: int = 3
## Бюджет генерации на кадр, мс (больше — быстрее прогрев, но крупнее фризы).
@export var frame_budget_ms: float = 3.0
## Число меш-вариантов для массовых типов (вариация цвета/формы).
@export var mass_variants: int = 3
## Тени массовки (деревья/камни): в low-пресете выключаются ради FPS.
var mass_shadows: bool = true
## Радиус теней в чанках от игрока (2b-lite): дальние чанки не попадают
## в проход теней — их меши не рисуются второй раз.
@export var shadow_radius_chunks: int = 1
var _shadow_center: Vector2i = Vector2i(-9999, -9999)

var _terrain: Node3D = null
var _player: Node3D = null
## Мерцание огня (опционально): сюда регистрируются костры чанков.
var fire_flicker: Node = null
var _chunks: Dictionary = {}         # Vector2i -> Node3D
var _chunk_stats: Dictionary = {}    # Vector2i -> { instances, mmi }
var _queue: Array[Vector2i] = []
var _prototypes: Dictionary = {}     # "type_variant" -> Array частей
## Бюджет склейки (2b-lite): сколько draw call срезали на уникальных пропах.
var _merge_before: int = 0
var _merge_after: int = 0

var _chunks_per_axis: int = 0
var _cell_size: float = 8.0
## Карта биомов: что за зона в чанке и с какой плотностью его наполнять.
var _biome: BiomeMap = null
## Кэш профиля НА ЧАНК (не на объект): 25 чанков × 1 сэмпл шума.
var _profile_cache: Dictionary = {}   # Vector2i -> профиль плотности


## Подключить стример: рельеф (height_at), игрок, сид мира.
## biome_map — необязательно: сцена уже могла создать его для модификатора
## рельефа; без него стример создаёт свой (сид тот же → карта идентична).
func setup(terrain: Node3D, player: Node3D, seed_value: int, biome_map: BiomeMap = null) -> void:
	_terrain = terrain
	_player = player
	world_seed = seed_value
	_chunks_per_axis = int(ceil(WORLD_SIZE / chunk_size))
	_cell_size = chunk_size / float(GRID_CELLS)
	_biome = biome_map if biome_map != null else BiomeMap.new()
	if _biome.world_seed != seed_value:
		_biome.setup(seed_value)
	_profile_cache.clear()


## Карта биомов (нужна тестам и debug-оверлею).
func get_biome_map() -> BiomeMap:
	return _biome

func _process(_delta: float) -> void:
	_update_streaming()


## Принудительно достроить все чанки без бюджета (тесты / прогрев).
func tick_now() -> void:
	_update_streaming()
	while not _queue.is_empty():
		_build_chunk(_queue.pop_front())


func get_stats() -> Dictionary:
	var instance_count: int = 0
	var mmi_count: int = 0
	for cell in _chunk_stats.keys():
		instance_count += int(_chunk_stats[cell]["instances"])
		mmi_count += int(_chunk_stats[cell]["mmi"])
	return {
		"chunks": _chunks.size(),
		"instances": instance_count,
		"mmi": mmi_count,
		"merge_before": _merge_before,
		"merge_after": _merge_after,
	}


func get_chunk(cell: Vector2i) -> Node3D:
	return _chunks.get(cell) as Node3D


# ------------------------------------------------------------------ потоковая логика

func _update_streaming() -> void:
	if _player == null or _terrain == null or _chunks_per_axis <= 0:
		return
	var center := _player_chunk()

	# Переезд в другой чанк → пересчитать, кому из чанков положены тени
	# (2b-lite: проход теней получают только ближние чанки).
	if center != _shadow_center:
		_shadow_center = center
		_apply_shadow_policy(center)

	# Удаление дальних чанков (порог строго больше порога спавна — гистерезис).
	for cell in _chunks.keys():
		if _chebyshev(cell, center) > despawn_radius_chunks:
			(_chunks[cell] as Node3D).queue_free()
			_chunks.erase(cell)
			_chunk_stats.erase(cell)

	# Очередь недостающих чанков — ближайшие первыми.
	var needed: Array[Vector2i] = []
	for cx in range(maxi(center.x - spawn_radius_chunks, 0), mini(center.x + spawn_radius_chunks, _chunks_per_axis - 1) + 1):
		for cz in range(maxi(center.y - spawn_radius_chunks, 0), mini(center.y + spawn_radius_chunks, _chunks_per_axis - 1) + 1):
			var cell := Vector2i(cx, cz)
			if not _chunks.has(cell) and not _queue.has(cell):
				needed.append(cell)
	needed.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chebyshev(a, center) < _chebyshev(b, center)
	)
	_queue.append_array(needed)

	# Генерация с бюджетом на кадр: без фризов на подгрузке.
	var started: int = Time.get_ticks_usec()
	var budget_usec: int = int(frame_budget_ms * 1000.0)
	while not _queue.is_empty():
		_build_chunk(_queue.pop_front())
		if Time.get_ticks_usec() - started > budget_usec:
			break


func _player_chunk() -> Vector2i:
	var half: float = WORLD_SIZE * 0.5
	var cell := Vector2i(
		floori((_player.global_position.x + half) / chunk_size),
		floori((_player.global_position.z + half) / chunk_size)
	)
	return Vector2i(
		clampi(cell.x, 0, _chunks_per_axis - 1),
		clampi(cell.y, 0, _chunks_per_axis - 1)
	)


func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Детерминированный сид чанка из мирового сида и координат.
func _chunk_seed(cell: Vector2i) -> int:
	var h: int = world_seed + 0x9E3779B9
	h = h ^ (cell.x * 73856093)
	h = h ^ (cell.y * 19349663)
	return h & 0x7FFFFFFF


## Центр чанка в мировых координатах (XZ).
func _chunk_center(cell: Vector2i) -> Vector2:
	var half: float = WORLD_SIZE * 0.5
	return Vector2(
		(cell.x + 0.5) * chunk_size - half,
		(cell.y + 0.5) * chunk_size - half
	)


## Профиль плотности чанка из карты биомов. Кэш — на чанк, не на объект:
## 25 чанков в работе ≈ 25 × 2 сэмпла шума за всю жизнь чанка.
func _chunk_profile(cell: Vector2i) -> Dictionary:
	if _profile_cache.has(cell):
		return _profile_cache[cell]
	var profile: Dictionary
	if _biome == null:
		# Страховка: до setup() чанки не строятся, но тесты могут дёрнуть раньше.
		profile = { "trees": 14, "rocks": 10, "houses": 1, "campfires": 1, "lanterns": 1, "crates": 1, "light_chance": 0.5 }
	else:
		var center: Vector2 = _chunk_center(cell)
		profile = _biome.profile_at(center.x, center.y)
	_profile_cache[cell] = profile
	return profile


# ------------------------------------------------------------------ сборка чанка

func _build_chunk(cell: Vector2i) -> void:
	var cell_seed: int = _chunk_seed(cell)
	var rng := RandomNumberGenerator.new()
	rng.seed = cell_seed
	var profile: Dictionary = _chunk_profile(cell)

	# Бюджет тёплого света: НЕ больше одного источника на чанк, решение — из сида
	# чанка и профиля зоны (в углах/периметре профиль запрещает свет целиком).
	var light_roll: bool = rng.randf() < float(profile.get("light_chance", 0.0))
	var light_placed: bool = false
	var origin := Vector3(
		cell.x * chunk_size - WORLD_SIZE * 0.5,
		0.0,
		cell.y * chunk_size - WORLD_SIZE * 0.5
	)
	var occupied: Dictionary = {}

	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [cell.x, cell.y]
	add_child(chunk)

	var instances: int = 0
	var mmi_count: int = 0

	# --- Массовые типы: placements копим, потом батчим в MultiMesh по вариантам.
	for type_index in MASS_TYPES.size():
		var def: Dictionary = MASS_TYPES[type_index]
		var placements: Array = []
		for i in int(profile.get(def["key"], 0)):
			var spot: Variant = _take_cell(rng, occupied)
			if spot == null:
				break
			var local: Vector3 = spot
			var world_xz := Vector3(origin.x + local.x, 0.0, origin.z + local.z)
			placements.append({
				"pos": Vector3(world_xz.x, _terrain.height_at(world_xz.x, world_xz.z), world_xz.z),
				"yaw": rng.randf() * TAU,
				"scale": rng.randf_range(0.85, 1.2),
				"variant": rng.randi_range(0, mass_variants - 1),
			})
		mmi_count += _batch_mass(chunk, def["script"], def["id"], type_index, placements, rng)
		instances += placements.size()

	# --- Уникальные типы: отдельные инстансы.
	for type_index in UNIQUE_TYPES.size():
		var def: Dictionary = UNIQUE_TYPES[type_index]
		for i in int(profile.get(def["key"], 0)):
			var spot: Variant = _take_cell(rng, occupied)
			if spot == null:
				break
			var world_xz := Vector3(origin.x + spot.x, 0.0, origin.z + spot.z)
			var gen := (def["script"] as GDScript).new() as Node3D
			if gen == null:
				continue
			# Имя детерминированное: без него Godot нумерует узлы глобальным
			# счётчиком и дерево чанка перестаёт быть воспроизводимым.
			gen.name = "Prop_%d_%d" % [type_index, i]
			gen.setup(rng.randi())
			if def["script"] == CrateGenerator:
				gen.set("variant", &"barrel" if rng.randf() < 0.35 else &"crate")
			gen.build()
			# 2b-lite: склейка частей пропа по материалу (дом 7→4, фонарь 4→3).
			# Коллизии и свет внутри пропа не трогаются.
			var merged: Vector2i = MeshMerger.merge_children(gen)
			_merge_before += merged.x
			_merge_after += merged.y
			gen.position = Vector3(world_xz.x, _terrain.height_at(world_xz.x, world_xz.z), world_xz.z)
			gen.rotation.y = rng.randf() * TAU
			if light_roll and not light_placed:
				if def["script"] == CampfireGenerator:
					_add_warm_light(gen, 0.55, 2.4, 8.0, true)
					light_placed = true
				elif def["script"] == LanternGenerator:
					_add_warm_light(gen, 2.1, 1.8, 7.0, false)
					light_placed = true
			var view_end: float = _view_distance() + 30.0
			for mi in gen.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).visibility_range_end = view_end
				(mi as MeshInstance3D).visibility_range_end_margin = 12.0
			chunk.add_child(gen)
			instances += 1

	_chunks[cell] = chunk
	_chunk_stats[cell] = { "instances": instances, "mmi": mmi_count }
	_apply_shadow_to_chunk(chunk, _wants_shadows(cell))


## Одна свободная ячейка 8×8 м: возвращает локальную позицию в чанке или null.
func _take_cell(rng: RandomNumberGenerator, occupied: Dictionary) -> Variant:
	for attempt in 24:
		var cx: int = rng.randi_range(0, GRID_CELLS - 1)
		var cz: int = rng.randi_range(0, GRID_CELLS - 1)
		var key := Vector2i(cx, cz)
		if occupied.has(key):
			continue
		occupied[key] = true
		return Vector3(
			(float(cx) + 0.5) * _cell_size + rng.randf_range(-2.2, 2.2),
			0.0,
			(float(cz) + 0.5) * _cell_size + rng.randf_range(-2.2, 2.2)
		)
	return null


## Батчинг массового типа в MultiMesh: по одному MMI на часть/вариант.
## Возвращает число созданных MultiMeshInstance3D.
func _batch_mass(chunk: Node3D, script: GDScript, type_id: String, type_index: int,
		placements: Array, rng: RandomNumberGenerator) -> int:
	var by_variant: Dictionary = {}
	for placement in placements:
		var v: int = int(placement["variant"])
		if not by_variant.has(v):
			by_variant[v] = []
		by_variant[v].append(placement)

	var created: int = 0
	for variant in by_variant.keys():
		var subset: Array = by_variant[variant]
		var parts: Array = _get_prototype(script, type_index, int(variant))
		for part_index in parts.size():
			var part: Dictionary = parts[part_index]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part["mesh"]
			mm.instance_count = subset.size()
			for i in subset.size():
				var basis := Basis(Vector3.UP, subset[i]["yaw"]).scaled(Vector3.ONE * float(subset[i]["scale"]))
				mm.set_instance_transform(i, Transform3D(basis, subset[i]["pos"]) * (part["local"] as Transform3D))
			var mmi := MultiMeshInstance3D.new()
			# Имя обязано быть уникальным (вариант + индекс части): дубликаты
			# Godot переименовывает глобальным счётчиком, и дерево перестаёт
			# быть детерминированным (@MultiMeshInstance3D@N). type_id —
			# стабильный короткий id из MASS_TYPES, а не имя файла.
			mmi.name = "MM_%s_v%d_p%d" % [type_id, int(variant), part_index]
			mmi.multimesh = mm
			mmi.material_override = part["material"]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mass_shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = _view_distance()
			mmi.visibility_range_end_margin = 12.0
			chunk.add_child(mmi)
			created += 1
	return created


## Прототип типа/варианта: части (меш + локальный трансформ + материал).
## Строится один раз на тип и переиспользуется всеми чанками.
func _get_prototype(script: GDScript, type_index: int, variant: int) -> Array:
	var key := "%d_%d" % [type_index, variant]
	if _prototypes.has(key):
		return _prototypes[key]
	# new() на GDScript возвращает Object: без явного приведения Godot
	# отказывает в присваивании в типизированную переменную Node3D.
	var gen := script.new() as Node3D
	if gen == null:
		push_warning("[CHUNKS] генератор типа %d не является Node3D — пропуск" % type_index)
		_prototypes[key] = []
		return _prototypes[key]
	gen.setup(world_seed * 131 + type_index * 17 + variant * 1013)
	gen.build()
	var parts: Array = []
	_collect_parts(gen, Transform3D.IDENTITY, parts)
	gen.free()
	# 2b-lite: части с одинаковым материалом → одна поверхность. Дерево
	# 4 части (ствол + 3 яруса одной хвойной краски) → 2 draw call.
	parts = MeshMerger.merge_parts(parts)
	_prototypes[key] = parts
	return parts


func _collect_parts(node: Node, xform: Transform3D, parts: Array) -> void:
	for child in node.get_children():
		var child_xform := xform
		if child is Node3D:
			child_xform = xform * (child as Node3D).transform
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			parts.append({
				"mesh": mi.mesh,
				"local": child_xform,
				"material": mi.material_override,
			})
		_collect_parts(child, child_xform, parts)


## Тёплый источник света на инстансе (костёр/фонарь).
## Тени выключены осознанно: куб-тень омни = 6 карт на источник, а вокруг
## игрока их до ~16; глубину дают тень луны + SSAO. Затухание 1.35 —
## мягкий тёплый круг, а не прожектор.
func _add_warm_light(parent: Node3D, y: float, energy: float, light_range: float,
		with_flicker: bool) -> void:
	var light := OmniLight3D.new()
	light.name = "WarmLight"
	light.light_color = Palette.WARM_LIGHT
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 22.0
	light.distance_fade_length = 8.0
	light.position.y = y
	parent.add_child(light)
	if with_flicker and fire_flicker != null and fire_flicker.has_method("register"):
		fire_flicker.call("register", light)


## Дистанция видимости: чуть больше радиуса спавна, чтобы чанки не «пропадали»
## на глазах; дальний туман (часть 3) скроет границу подгрузки.
func _view_distance() -> float:
	return float(spawn_radius_chunks + 1) * chunk_size


# ------------------------------------------------------------------ тени (2b-lite)

## Положены ли тени чанку: только в радиусе shadow_radius_chunks от игрока.
func _wants_shadows(cell: Vector2i) -> bool:
	if not mass_shadows:
		return false
	return _chebyshev(cell, _player_chunk()) <= shadow_radius_chunks


func _apply_shadow_policy(center: Vector2i) -> void:
	for cell in _chunks.keys():
		_apply_shadow_to_chunk(_chunks[cell] as Node3D,
			mass_shadows and _chebyshev(cell, center) <= shadow_radius_chunks)


## Включить/выключить тени у всех геометрических инстансов чанка
## (массовка MultiMesh и склеенные меши уникальных пропов).
func _apply_shadow_to_chunk(chunk: Node3D, enabled: bool) -> void:
	var mode: GeometryInstance3D.ShadowCastingSetting = \
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in chunk.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = mode
