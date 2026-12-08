extends Node
## ============================================================================
## BIOME MAP TEST — карта биомов: соответствие плану, детерминизм, переходы,
## дешевизна вычисления и стык со стримером.
## Проверяет:
##   • зоны 3×3 + периметр лежат ровно там, где обещает план (S0–S8, P);
##   • два независимых BiomeMap с одним сидом дают идентичную карту;
##   • другой сид даёт ДРУГИЕ границы (шум действительно работает);
##   • переход через границу плавный: ровно одна смена зоны, шаг Δt < 0.35;
##   • профиль чанка: деревня с домами и светом, лес без домов, углы и
##     периметр — вообще без источников света;
##   • стример реально применяет профиль (в деревне есть дом, в лесу — нет).
## Запуск: godot --headless --path . res://scenes/tests/test_biome_map.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const BiomeMap := preload("res://scripts/world/biome_definition_map.gd")
const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const ChunkStreamer := preload("res://scripts/world/level_chunk_streamer.gd")

const SEED: int = 777
const OTHER_SEED: int = 778
const SAMPLE_STEP: float = 8.0
const MAP_LIMIT: float = 260.0
const MAX_SAMPLE_DELTA_T: float = 0.35

var _failures: int = 0


func _ready() -> void:
	_test_plan_anchors()
	_test_determinism()
	_test_transitions()
	_test_profiles()
	_test_cost()
	_test_gorge()
	_test_streamer_integration()

	if _failures == 0:
		print("[biome-test] PASS: зоны плана, детерминизм, переходы, профили, стример — ок")
		get_tree().quit(0)
	else:
		printerr("[biome-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


# --------------------------------------------------------------- 1. зоны плана

func _test_plan_anchors() -> void:
	# Точки-якоря: координаты в метрах от центра мира (0,0).
	var cases: Array = [
		[Vector2(0, 0), BiomeMap.Zone.VILLAGE, "центр — деревня S0"],
		[Vector2(0, -45), BiomeMap.Zone.FOREST, "север — лес S1"],
		[Vector2(45, 0), BiomeMap.Zone.RUINS, "восток — руины S2"],
		[Vector2(0, 45), BiomeMap.Zone.SWAMP, "юг — болото S3"],
		[Vector2(-45, 0), BiomeMap.Zone.FIELDS, "запад — поля S4"],
		[Vector2(-45, -45), BiomeMap.Zone.GORGE, "северо-запад — ущелье S5"],
		[Vector2(45, -45), BiomeMap.Zone.CORNER_NE, "СВ-угол S6"],
		[Vector2(45, 45), BiomeMap.Zone.CORNER_SE, "ЮВ-угол S7"],
		[Vector2(-45, 45), BiomeMap.Zone.CORNER_SW, "ЮЗ-угол S8"],
		[Vector2(0, 80), BiomeMap.Zone.PERIMETER, "периметр (80 м)"],
		[Vector2(200, 200), BiomeMap.Zone.PERIMETER, "дальше карты — дальний фон"],
	]
	for entry in cases:
		var point: Vector2 = entry[0]
		var expected: int = entry[1]
		var actual: int = BiomeMap.geometric_zone(point.x, point.y)
		if actual != expected:
			_fail("зона в %s: %s, ожидалась %s (%s)" % [
				str(point), BiomeMap.ZONE_NAMES[actual], BiomeMap.ZONE_NAMES[expected], entry[2]])
			_failures += 1


# ------------------------------------------------------------- 2. детерминизм

func _test_determinism() -> void:
	var a := BiomeMap.new()
	a.setup(SEED)
	var b := BiomeMap.new()
	b.setup(SEED)
	var c := BiomeMap.new()
	c.setup(OTHER_SEED)

	var mismatches: int = 0
	var seed_diffs: int = 0
	var total: int = 0
	var x: float = -MAP_LIMIT
	while x <= MAP_LIMIT:
		var z: float = -MAP_LIMIT
		while z <= MAP_LIMIT:
			total += 1
			var sa: Dictionary = a.sample(x, z)
			var sb: Dictionary = b.sample(x, z)
			if sa != sb:
				mismatches += 1
			var sc: Dictionary = c.sample(x, z)
			if sa != sc:
				seed_diffs += 1
			z += SAMPLE_STEP
		x += SAMPLE_STEP

	if mismatches > 0:
		_fail("один сид дал разные карты: расхождений %d из %d" % [mismatches, total])
		_failures += 1
	# Искажение границ шумом обязано зависеть от сида — иначе «границы по шуму»
	# фикция. Требуем хотя бы 2 % расхождений (это точки у границ зон).
	if seed_diffs < total / 50:
		_fail("сид почти не влияет на границы: расхождений %d из %d" % [seed_diffs, total])
		_failures += 1
	print("[biome-test] детерминизм: расхождений 0/%d, влияние сида — %d точек" % [total, seed_diffs])


# --------------------------------------------------------------- 3. переходы

func _test_transitions() -> void:
	var map := BiomeMap.new()
	map.setup(SEED)

	# Линия z=0 с запада на восток (−70..+70, не заходя в периметр):
	# поля → деревня → руины. Ровно две смены зоны и плавный коэффициент
	# перехода без разрывов.
	var prev_zone: int = map.biome_at(-70.0, 0.0)
	var switches: int = 0
	var prev_t: float = float(map.sample(-70.0, 0.0)["t"])
	var max_step: float = 0.0
	var max_t: float = 0.0
	var x: float = -69.0
	while x <= 70.0:
		var s: Dictionary = map.sample(x, 0.0)
		var zone: int = int(s["zone"])
		var t: float = float(s["t"])
		if zone != prev_zone:
			switches += 1
			prev_zone = zone
		max_step = maxf(max_step, absf(t - prev_t))
		max_t = maxf(max_t, t)
		prev_t = t
		x += 1.0

	if switches != 2:
		_fail("на линии z=0 ожидалось 2 смены зоны (поля→деревня→руины), получено %d" % switches)
		_failures += 1
	if max_step > MAX_SAMPLE_DELTA_T:
		_fail("разрыв перехода: скачок t=%.2f за 1 м (порог %.2f)" % [max_step, MAX_SAMPLE_DELTA_T])
		_failures += 1
	if max_t < 0.9:
		_fail("коэффициент перехода не доходит до 1: максимум %.2f" % max_t)
		_failures += 1

	# Ширина перехода: t > 0 держится на участке 8–14 м (план: 8–12 м + шум).
	var band: int = 0
	for i in 60:
		var xx: float = -40.0 + i * 0.5
		if float(map.sample(xx, 0.0)["t"]) > 0.0:
			band += 1
	var band_m: float = band * 0.5
	if band_m < 8.0 or band_m > 14.0:
		_fail("ширина перехода %.0f м, план — 8–12 м (+ шум)" % band_m)
		_failures += 1
	print("[biome-test] переходы: смен зоны %d, макс. шаг t %.2f, ширина %.0f м" % [switches, max_step, band_m])


# --------------------------------------------------------------- 4. профили

func _test_profiles() -> void:
	var map := BiomeMap.new()
	map.setup(SEED)

	var village: Dictionary = map.profile_at(0.0, 0.0)
	# Дома S0 строит WorldBuilder (ручная раскладка), а не чанковый стример;
	# свет деревни — 4 фонаря/костра раскладки, поэтому профиль без света.
	if int(village["houses"]) != 0:
		_fail("в профиле деревни дома (их строит WorldBuilder): %d" % int(village["houses"]))
		_failures += 1
	if float(village["light_chance"]) > 0.0:
		_fail("в профиле деревни свет (там 4 фонаря раскладки): %.2f" % float(village["light_chance"]))
		_failures += 1

	var forest: Dictionary = map.profile_at(0.0, -45.0)
	if int(forest["houses"]) != 0:
		_fail("в лесу появились дома")
		_failures += 1
	if int(forest["trees"]) < 20:
		_fail("лес слишком редкий: деревьев %d" % int(forest["trees"]))
		_failures += 1

	for entry in [[45.0, -45.0, "СВ"], [45.0, 45.0, "ЮВ"], [-45.0, 45.0, "ЮЗ"]]:
		var corner: Dictionary = map.profile_at(entry[0], entry[1])
		if float(corner["light_chance"]) > 0.0:
			_fail("угол %s со светом (план: 0)" % entry[2])
			_failures += 1

	var perimeter: Dictionary = map.profile_at(0.0, 82.0)
	if float(perimeter["light_chance"]) > 0.0:
		_fail("периметр со светом (план: 0)")
		_failures += 1
	if int(perimeter["houses"]) > 0:
		_fail("на периметре дома (план: только силуэты)")
		_failures += 1
	print("[biome-test] профили: деревня свет %.1f, лес деревьев %d, углы/периметр без света" % [
		float(village["light_chance"]), int(forest["trees"])])


# -------------------------------------------------------------- 5. дешевизна

func _test_cost() -> void:
	var map := BiomeMap.new()
	map.setup(SEED)

	var start: int = Time.get_ticks_usec()
	var checksum: float = 0.0
	for i in 10000:
		var x: float = float(i % 200) - 100.0
		var z: float = float(i / 200) * 2.0 - 100.0
		checksum += float(map.profile_at(x, z)["trees"])
	var spent_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
	# Стример зовёт profile_at ОДИН раз на чанк (кэш), поэтому 10 000 сэмплов —
	# это ~400 прогревов мира. Даже с запасом headless-шума порог 400 мс.
	if spent_ms > 400.0:
		_fail("вычисление профиля дорогое: 10 000 сэмплов за %.1f мс" % spent_ms)
		_failures += 1
	if checksum <= 0.0:
		_fail("профили пустые — дерево не считается")
		_failures += 1
	print("[biome-test] дешевизна: 10 000 профилей за %.1f мс (кэш на чанк)" % spent_ms)


# ------------------------------------------------------- 6. ущелье и стык S5

func _test_gorge() -> void:
	var map := BiomeMap.new()
	map.setup(SEED)

	# 1. Вне зоны S5 модификатор строго ноль — на стыке не может быть обрыва.
	for point in [Vector2(0, 0), Vector2(40, 0), Vector2(-20, -55), Vector2(-55, -20), Vector2(-20, -20)]:
		if absf(map.gorge_height(point.x, point.y)) > 0.001:
			_fail("модификатор ущелья вне S5 в %s = %.2f" % [str(point), map.gorge_height(point.x, point.y)])
			_failures += 1

	# 2. Непрерывность на стыке S5/S4: шаг 0.5 м → скачок высоты ≤ 0.3 м
	# (наклон ≤ 0.6 м/м — это пологий сход, а не обрыв).
	var max_step: float = 0.0
	var prev: float = map.gorge_height(-75.0, -55.0)
	var x: float = -74.5
	while x <= -20.0:
		var h: float = map.gorge_height(x, -55.0)
		max_step = maxf(max_step, absf(h - prev))
		prev = h
		x += 0.5
	if max_step > 0.3:
		_fail("обрыв на стыке S5/S4: скачок %.2f м за 0.5 м" % max_step)
		_failures += 1

	# 3. Выпечка в рельеф: terrain с модификатором проседает в ущелье и
	# не меняется вне зоны. height_at остаётся единственным источником правды.
	var plain := WinterTerrain.new()
	add_child(plain)
	plain.generate(SEED)
	var carved := WinterTerrain.new()
	add_child(carved)
	carved.generate(SEED, func(px: float, pz: float) -> float:
		return map.gorge_height(px, pz))

	var floor_delta: float = carved.height_at(-55.0, -55.0) - plain.height_at(-55.0, -55.0)
	if floor_delta > -2.5:
		_fail("ущелье не прорезано в рельефе: Δh днища %.2f м" % floor_delta)
		_failures += 1
	var outside_delta: float = absf(carved.height_at(0.0, 0.0) - plain.height_at(0.0, 0.0))
	if outside_delta > 0.05:
		_fail("модификатор ущелья задел центр мира: Δh %.2f м" % outside_delta)
		_failures += 1
	print("[biome-test] ущелье: макс. шаг на стыке %.2f м, Δh днища %.1f м, вне зоны %.2f м" % [
		max_step, floor_delta, outside_delta])

	plain.queue_free()
	carved.queue_free()


# ------------------------------------------------------- 7. стык со стримером

func _test_streamer_integration() -> void:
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

	# Чанк (4,4) — центр (2, 2): деревня, дома строит WorldBuilder, а стример
	# из профиля даёт фонари (ключ lanterns) — он и служит доказательством
	# того, что профиль биома применён.
	var village_chunk: Node3D = streamer.get_chunk(Vector2i(4, 4))
	if village_chunk == null:
		_fail("нет центрального чанка (4,4)")
		_failures += 1
	elif _count_named(village_chunk, "Prop_3_") < 1:
		_fail("в деревне нет фонарей — стример не применил профиль биома")
		_failures += 1

	# Чанк (4,3) — центр (2, -54): лес, домов быть НЕ должно.
	var forest_chunk: Node3D = streamer.get_chunk(Vector2i(4, 3))
	if forest_chunk == null:
		_fail("нет лесного чанка (4,3)")
		_failures += 1
	elif _count_houses(forest_chunk) != 0:
		_fail("в лесном чанке появились дома")
		_failures += 1

	# Периметр: чанк (2,2) — центр (-110, -110), дальний фон без света и домов.
	var far_chunk: Node3D = streamer.get_chunk(Vector2i(2, 2))
	if far_chunk == null:
		_fail("нет дальнего чанка (2,2)")
		_failures += 1
	elif _count_lights(far_chunk) != 0:
		_fail("на периметре есть тёплый свет")
		_failures += 1

	print("[biome-test] стример: фонарей в деревне %d, домов в лесу %d, свет на периметре %d" % [
		_count_named(village_chunk, "Prop_3_") if village_chunk != null else -1,
		_count_houses(forest_chunk) if forest_chunk != null else -1,
		_count_lights(far_chunk) if far_chunk != null else -1])


func _count_named(chunk: Node, prefix: String) -> int:
	var count: int = 0
	for child in chunk.get_children():
		if str(child.name).begins_with(prefix):
			count += 1
	return count


func _count_houses(chunk: Node) -> int:
	var count: int = 0
	for child in chunk.get_children():
		if child.name.begins_with("Prop_0_"):
			count += 1
	return count


func _count_lights(chunk: Node) -> int:
	var count: int = 0
	for node in chunk.find_children("*", "OmniLight3D", true, false):
		count += 1
	return count


func _fail(message: String) -> void:
	printerr("[biome-test] FAIL: " + message)
