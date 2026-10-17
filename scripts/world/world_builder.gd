extends Node
class_name WorldBuilder
## «ВЕДМАК 90» — world_builder.gd: строит ночной low-poly ландшафт, деревню,
## окружение и связанную с построением графику (небо, освещение, коллизии GPU).
## Отвечает ТОЛЬКО за мир/окружение; игрока и врагов НЕ создаёт.

# Половина стороны карты (±90 м): экспансия до 180×180.
const WORLD_EXTENT: float = 180.0

# --- Профиль дорогой графики ------------------------------------------------
# false — рабочая конфигурация, снятая по замерам: SDFGI на RTX 3070 дал 12 FPS
#   и белые артефакты-«сетки» на ночной сцене, объёмный туман — 32 FPS при 1080p.
#   Целевое железо слабее 3070, цель — 60 FPS, поэтому оба эффекта выключены.
# true — кинематографичный профиль (SDFGI + God Rays). Включать только на
#   машине заметно мощнее целевой: профиль забирает бюджет кадров целиком.
const ENABLE_EXPENSIVE_GI: bool = false

# Микрорельеф материалов: общая шумовая карта шероховатости. Одна текстура на
# весь мир, поэтому это не стоит ни VRAM, ни лишних вызовов отрисовки.
const ENABLE_MATERIAL_DETAIL: bool = true

# Буферы для MultiMesh (одна геометрия → 1 draw call на тип).
var _tree_trunks: Array[Transform3D] = []
var _tree_crowns: Array[Transform3D] = []
var _rock_transforms: Array[Transform3D] = []
var _grass_transforms: Array[Transform3D] = []
var _fence_rails: Array[Transform3D] = []
var _cliff_transforms: Array[Transform3D] = []

var _lamp_lights: Array[OmniLight3D] = []

# Кэш материалов: одинаковые параметры → один Resource (меньше памяти,
# меньше узлов ресурсов, шанс на авто-батчинг draw calls). Ключ обязан
# соответствовать параметрам: повторный вызов с тем же ключом возвращает
# уже созданный ресурс и НЕ перезаписывает его параметры.
var _materials: Dictionary = {}

# Карта микрорельефа — общая на весь мир, создаётся лениво при первом материале.
var _detail_noise: NoiseTexture2D

# Корень сцены (World3D) для Environment/освещения и контейнер $World для геометрии.
var _world_root: Node3D
var _world_node: Node3D

# ------------------------------------------------------------------ процедурная раскладка
# Посёлок больше не собран из литералов: generate_layout() детерминированно по
# сиду раскладывает дома, фонари, костры, утварь, деревья, холмы и точки спавна
# врагов, а build_village()/build_terrain() только инстанциируют готовый план.
# Один и тот же сид — один и тот же мир; сид 0 — новый мир на каждый запуск.

const CLEARING_RADIUS: float = 5.0     # свободная поляна вокруг спавна игрока
const ROAD_HALF_WIDTH: float = 1.2     # дорога: полоса 2.4 м
const HOUSE_COUNT: int = 3
const HOUSE_RADIUS: float = 3.2        # описанная окружность дома 4.6 x 4.0
const LAMP_COUNT: int = 6
const LAMP_LIGHTS: int = 3             # бюджет реальных источников света
const FIRE_COUNT: int = 4
const FIRE_LIGHTS: int = 1
const CRATE_COUNT: int = 4
const BARREL_CLUSTERS: int = 2
const HAYSTACK_COUNT: int = 3
const TREE_COUNT: int = 12
const HILL_COUNT: int = 4
const ENEMY_SPAWN_COUNT: int = 8
const ENEMY_SPAWN_MIN_RADIUS: float = 9.5
const ENEMY_SPAWN_MAX_RADIUS: float = 15.5
const ENEMY_SPAWN_SEPARATION: float = 2.6
const LAYOUT_ATTEMPTS: int = 600

var _rng := RandomNumberGenerator.new()
var _layout: Dictionary = {}
## Занятые пятна: { "pos": Vector3, "radius": float } — всё, что уже стоит в мире.
var _occupied: Array[Dictionary] = []


## Передаём ссылки на корни мира. world_root — сам узел World3D (self сцены),
## world_node — контейнер $World, куда складывается геометрия.
func initialize(world_root: Node3D, world_node: Node3D) -> void:
	_world_root = world_root
	_world_node = world_node


## Мигающие лампы/костры — отдаём массив оркестратору для анимации в _process.
func get_lamp_lights() -> Array[OmniLight3D]:
	return _lamp_lights


## Сид, по которому реально собрана раскладка (при world_seed=0 сюда
## попадает случайное значение, зафиксированное на этот запуск).
func get_seed() -> int:
	return int(_rng.seed)


# ------------------------------------------------------------------ процедурная раскладка

## Детерминированная раскладка посёлка. world_seed = 0 — случайный мир.
func generate_layout(world_seed: int) -> void:
	_rng.seed = world_seed if world_seed != 0 else randi()
	_layout = {
		"houses": [],
		"lamps": [],
		"fires": [],
		"crates": [],
		"barrel_clusters": [],
		"haystacks": [],
		"signposts": [],
		"trees": [],
		"hills": [],
		"enemy_spawns": [],
	}
	_occupied.clear()

	# Ориентиры ближе к центру: колодец, камни, телега.
	_layout["well"] = _find_spot(1.3, 4.8, 7.5)
	_layout["rock_cluster"] = _find_spot(1.3, 4.8, 10.0)
	_layout["cart"] = { "pos": _find_spot(1.7, 6.0, 10.0), "yaw": _rng.randf() * TAU }
	_place_houses()
	_place_lamps()
	_place_fires()
	_place_crates()
	_place_barrels()
	_place_haystacks()
	_place_signposts()
	_place_hills()
	_place_trees()
	_place_enemy_spawns()
	_layout["fence_side"] = _rng.randi_range(0, 3)


## Точки спавна врагов из раскладки (копия — вызывающий не мутирует план).
func get_enemy_spawn_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for point: Vector3 in _layout["enemy_spawns"]:
		result.append(point)
	return result


## Свободно ли место: не на поляне спавна, не на дорогах, не пересекается с
## уже стоящими объектами. ignore_road — для фонарей/указателей, которым
## положено стоять у самой обочины.
func _is_free(pos: Vector3, radius: float, margin: float = 0.6, ignore_road: bool = false) -> bool:
	var flat := Vector2(pos.x, pos.z)
	if flat.length() < CLEARING_RADIUS + radius:
		return false
	if not ignore_road:
		var road_gap: float = ROAD_HALF_WIDTH + radius + margin
		if absf(pos.x) < road_gap or absf(pos.z) < road_gap:
			return false
	for entry: Dictionary in _occupied:
		var other: Vector3 = entry["pos"]
		if flat.distance_to(Vector2(other.x, other.z)) < radius + float(entry["radius"]) + margin:
			return false
	return true


## Подбор свободного места на кольце [min_radius, max_radius]: rejection
## sampling по сиду с детерминированным fallback, чтобы мир всегда собирался.
func _find_spot(radius: float, min_radius: float, max_radius: float,
		margin: float = 0.8, ignore_road: bool = false) -> Vector3:
	for attempt in LAYOUT_ATTEMPTS:
		var angle: float = _rng.randf() * TAU
		var dist: float = _rng.randf_range(min_radius, max_radius)
		var pos := Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		if _is_free(pos, radius, margin, ignore_road):
			_occupied.append({ "pos": pos, "radius": radius })
			return pos
	# Fallback: обход кольца min_radius без запаса, затем — фиксированная точка.
	for i in 16:
		var angle2: float = TAU * float(i) / 16.0
		var pos2 := Vector3(cos(angle2) * min_radius, 0.0, sin(angle2) * min_radius)
		if _is_free(pos2, radius, 0.0, ignore_road):
			_occupied.append({ "pos": pos2, "radius": radius })
			return pos2
	_occupied.append({ "pos": Vector3(min_radius, 0.0, 0.0), "radius": radius })
	return Vector3(min_radius, 0.0, 0.0)


## Точка у обочины: пробуем ровно там, где задумано, иначе — свободное место.
func _find_roadside(along: float, side_offset: float, on_z_road: bool,
		radius: float, margin: float) -> Vector3:
	var pos: Vector3 = Vector3(along, 0.0, side_offset) if on_z_road else Vector3(side_offset, 0.0, along)
	if _is_free(pos, radius, margin, true):
		_occupied.append({ "pos": pos, "radius": radius })
		return pos
	return _find_spot(radius, 4.0, 12.0, margin)


func _place_houses() -> void:
	var houses: Array = _layout["houses"]
	for i in HOUSE_COUNT:
		var pos: Vector3 = _find_spot(HOUSE_RADIUS, 7.0, 13.5, 1.6)
		var yaw: float = float(_rng.randi_range(0, 3)) * PI * 0.5
		houses.append({ "pos": pos, "yaw": yaw })


func _place_lamps() -> void:
	var lamps: Array = _layout["lamps"]
	for i in LAMP_COUNT:
		var on_z_road: bool = i % 2 == 0
		var along: float = _rng.randf_range(4.0, 12.5) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var side: float = 2.8 if _rng.randf() < 0.5 else -2.8
		var pos: Vector3 = _find_roadside(along, side, on_z_road, 0.5, 0.8)
		lamps.append({ "pos": pos, "light": i < LAMP_LIGHTS })


func _place_fires() -> void:
	var fires: Array = _layout["fires"]
	for i in FIRE_COUNT:
		var pos: Vector3 = _find_spot(0.95, 5.5, 12.0, 1.0)
		fires.append({ "pos": pos, "light": i < FIRE_LIGHTS })


func _place_crates() -> void:
	var crates: Array = _layout["crates"]
	for i in CRATE_COUNT:
		crates.append(_find_spot(0.8, 4.8, 11.0, 0.6))


func _place_barrels() -> void:
	var clusters: Array = _layout["barrel_clusters"]
	for i in BARREL_CLUSTERS:
		clusters.append(_find_spot(1.2, 6.0, 11.0, 0.8))


func _place_haystacks() -> void:
	var haystacks: Array = _layout["haystacks"]
	for i in HAYSTACK_COUNT:
		var pos: Vector3 = _find_spot(1.3, 10.0, 15.0, 1.0)
		haystacks.append({
			"pos": pos,
			"radius": _rng.randf_range(1.1, 1.4),
			"height": _rng.randf_range(1.5, 2.0),
		})


func _place_signposts() -> void:
	var signposts: Array = _layout["signposts"]
	for i in 2:
		var on_z_road: bool = i == 0
		var along: float = _rng.randf_range(3.5, 8.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var side: float = 3.4 if _rng.randf() < 0.5 else -3.4
		var pos: Vector3 = _find_roadside(along, side, on_z_road, 0.4, 0.6)
		signposts.append({ "pos": pos, "yaw": _rng.randf() * TAU })


func _place_hills() -> void:
	var hills: Array = _layout["hills"]
	for i in HILL_COUNT:
		var radius: float = _rng.randf_range(5.5, 8.0)
		var pos: Vector3 = _find_spot(radius, 18.0, 24.0, 1.0)
		pos.y = _rng.randf_range(-0.6, -0.4)  # как у ручных холмов: чуть утоплены
		hills.append({
			"pos": pos,
			"radius": radius,
			"height": _rng.randf_range(1.2, 1.7),
			"color": Color(
				_rng.randf_range(0.11, 0.14),
				_rng.randf_range(0.12, 0.15),
				_rng.randf_range(0.09, 0.12)
			),
		})


func _place_trees() -> void:
	var trees: Array = _layout["trees"]
	for i in TREE_COUNT:
		trees.append(_find_spot(1.0, 10.5, 16.5, 1.0))


## Враги спавнятся веером: каждому — свой сектор кольца, чтобы не сбивались
## в кучу и не появлялись вплотную к игроку.
func _place_enemy_spawns() -> void:
	var spawns: Array = _layout["enemy_spawns"]
	for i in ENEMY_SPAWN_COUNT:
		var sector_start: float = TAU * float(i) / float(ENEMY_SPAWN_COUNT)
		var sector_span: float = TAU / float(ENEMY_SPAWN_COUNT)
		var placed: bool = false
		for attempt in LAYOUT_ATTEMPTS:
			var angle: float = sector_start + _rng.randf() * sector_span
			var dist: float = _rng.randf_range(ENEMY_SPAWN_MIN_RADIUS, ENEMY_SPAWN_MAX_RADIUS)
			var pos := Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
			if _is_free(pos, 0.5, 0.8) and _far_from_other_spawns(spawns, pos):
				spawns.append(pos)
				placed = true
				break
		if not placed:
			spawns.append(Vector3(cos(sector_start) * 13.0, 0.0, sin(sector_start) * 13.0))


func _far_from_other_spawns(spawns: Array, pos: Vector3) -> bool:
	for other: Vector3 in spawns:
		if Vector2(other.x - pos.x, other.z - pos.z).length() < ENEMY_SPAWN_SEPARATION:
			return false
	return true


## Фабрика материалов с кэшем: одинаковый (albedo, roughness, metallic, emission)
## должен жить под одним ключом. Повторное использование одного Resource для
## многих мешей дешевле, чем создание нового StandardMaterial3D на каждый объект.
## ShaderMaterial (трава/кроны) через этот метод НЕ проходит — у них свои параметры.
func _get_or_create_material(key: StringName, albedo: Color, roughness: float = 1.0,
		metallic: float = 0.0, emission: Color = Color.BLACK,
		emission_energy: float = 0.0) -> StandardMaterial3D:
	if _materials.has(key):
		var cached := _materials[key] as StandardMaterial3D
		if not cached.albedo_color.is_equal_approx(albedo):
			push_warning("Material cache: key '%s' reused with different albedo — keeping first version." % key)
		return cached
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if ENABLE_MATERIAL_DETAIL:
		# Шероховатость перестаёт быть константой и «играет» по поверхности.
		# Трипланар в мировых координатах обязателен: иначе одна и та же
		# текстура растянется на 90-метровом полу и сожмётся в неразличимое
		# пятно на бочке. Он же снимает зависимость от UV, которых у примитивов
		# нет вовсе.
		mat.roughness_texture = _get_detail_noise()
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_materials[key] = mat
	return mat


## Карта микрорельефа, одна на весь мир. Градиент поджат в верхнюю часть
## диапазона: шум должен разнообразить шероховатость, а не превратить все
## поверхности в глянец (белый = 1.0 = исходная шероховатость без изменений).
func _get_detail_noise() -> NoiseTexture2D:
	if _detail_noise != null:
		return _detail_noise
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.72, 0.72))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	_detail_noise = tex
	return tex


# ------------------------------------------------------------------ графика

func setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	_world_root.add_child(env_node)

	var env := Environment.new()

	# Настоящая ночь: ProceduralSky в глубокий индиго / тёмно-фиолетовый, без солнца.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.03, 0.11)
	sky_mat.sky_horizon_color = Color(0.11, 0.045, 0.17)
	sky_mat.sky_curve = 0.09
	sky_mat.sky_energy_multiplier = 0.35
	sky_mat.ground_bottom_color = Color(0.008, 0.012, 0.03)
	sky_mat.ground_horizon_color = Color(0.09, 0.035, 0.14)
	sky_mat.sun_angle_max = 5.0
	sky_mat.sun_curve = 0.05
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.background_sky = sky
	env.background_energy_multiplier = 1.25

	# SDFGI выключен: на инди-железе стоит ~600 МБ VRAM и режет FPS.
	# Вместо него — ACES + Glow + Volumetric Fog дают неоновую ночь без GI-оверхеда.
	# Для мощных ПК можно вернуть: env.sdfgi_enabled = true

	# Луна — единственный источник жёсткого света; тени длинные.
	# Ambient поднят: ночь читается, но силуэты и роботы хорошо различимы.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.29, 0.42)
	env.ambient_light_energy = 0.9

	# --- AAA СВЕТОСИЛА И ТЕНИ (Хирургическая интеграция)
	# SDFGI ОТКЛЮЧЁН (был включён с каскадами 2): на практике даёт катастрофу —
	# FPS 12, Draw Calls 1021, Primitives 652k на RTX 3070 + белые артефакты-
	# «сетки» на экране (известный баг каскадов SDFGI на тёмных ночных сценах).
	# Глубину дают дешёвые SSAO + SSIL; можно вернуть только на очень мощных ПК.
	env.sdfgi_enabled = false
	if ENABLE_EXPENSIVE_GI:
		# Отскок света от земли и стен изб. min_cell_size и max_distance —
		# именно те два числа, что определяют цену эффекта: сетка вокселей
		# размазывается на всё пространство, поэтому дальность ограничена.
		env.sdfgi_enabled = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.5
		env.sdfgi_max_distance = 120.0
		env.sdfgi_use_occlusion = true
		env.sdfgi_read_sky_light = true
		env.sdfgi_energy = 0.8
		env.sdfgi_bounce_feedback = 0.2
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.5

	# SSIL ОТКЛЮЧЁН: тоже дорогой screen-space ray-marching. SSAO остаётся —
	# он даёт основную глубину на стыках кубов и стоит заметно меньше.
	env.ssil_enabled = false
	env.ssil_radius = 2.5
	env.ssil_intensity = 1.0

	# Базовый экспоненциальный туман (редкий — дальность видимости для боя).
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.014
	env.fog_light_color = Color(0.06, 0.075, 0.13)
	env.fog_sky_affect = 0.0

	# Объёмный туман ОТКЛЮЧЁН: полноэкранный ray-marching стоит ~30-40% FPS
	# (FPS 32 при 1080p на RTX 3070). Оставлен дешёвый экспоненциальный туман,
	# который даёт ту же дымку без ценника по кадрам. God Rays энергия у ламп
	# сохранена на будущее включение на мощном железе.
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.03, 0.04, 0.09)
	env.volumetric_fog_emission = Color(0.006, 0.012, 0.03)
	env.volumetric_fog_length = 48.0
	if ENABLE_EXPENSIVE_GI:
		# Лучи света от луны и фонарей. Дальность ограничена намеренно: цена
		# эффекта растёт с длиной луча, а на 32 м туман уже перекрыт обычным
		# экспоненциальным и разницы не видно. Тени луны обязательны —
		# без них лучи физически неоткуда взять.
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.03
		env.volumetric_fog_albedo = Color(0.7, 0.75, 0.85)
		env.volumetric_fog_emission = Color(0.05, 0.05, 0.1)
		env.volumetric_fog_length = 32.0
		env.volumetric_fog_detail_spread = 2.0

	# ACES — убирает серую грязь из теней, даёт сочный кинематографичный контраст.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.2

	# Glow: сочный блум вокруг эмиссивных элементов (глаза, фонари, рукоять меча).
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 2.0

	env_node.environment = env


func setup_lights() -> void:
	var lighting := Node3D.new()
	lighting.name = "Lighting"
	_world_root.add_child(lighting)

	# Жёсткий лунный свет с длинными тенями.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	# Угол ниже прежнего (-52): тени вытягиваются и дают тот самый «длинный
	# вечерний» силуэт. Цвет холоднее — луна не должна быть тёплой, тёплое
	# отдано фонарям и кострам, за счёт этого ночь читается как ночь.
	# Энергия оставлена 1.35: экспозиция (ambient 0.9 + ACES 1.2) уже
	# сбалансирована, понижение здесь просто вернуло бы серые тени обратно.
	moon.rotation_degrees = Vector3(-45, -28, 0)
	moon.light_energy = 1.35
	moon.light_color = Color(0.6, 0.7, 0.95)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	lighting.add_child(moon)


# ------------------------------------------------------------------ земля и деревня

func build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	_world_node.add_child(ground)

	# Через общую фабрику: пол — самая большая поверхность в кадре, и микрорельеф
	# на нём заметнее всего. Кэш отдаёт один и тот же ресурс на все вызовы.
	var soil := _get_or_create_material(&"ground_soil", Color(0.13, 0.12, 0.1), 1.0)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	# Толщина 2.0 м: физический движок гарантированно фиксирует столкновение,
	# игрок не проваливается под карту при микро-задержке инициализации сервера.
	box.size = Vector3(90.0, 2.0, 90.0)
	mesh.mesh = box
	mesh.set_surface_override_material(0, soil)
	mesh.position.y = -1.0
	ground.add_child(mesh)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(90.0, 2.0, 90.0)
	col.shape = shape
	col.position.y = -1.0
	ground.add_child(col)

	# Дороги — две пересекающиеся полосы.
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.2, 0.2, 0.22)
	road_mat.roughness = 0.95
	for cfg in [
		{ "size": Vector3(2.4, 0.05, 44.0), "pos": Vector3(0.0, 0.01, 0.0) },
		{ "size": Vector3(44.0, 0.05, 2.4), "pos": Vector3(0.0, 0.01, 0.0) },
	]:
		var road := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = cfg.size
		road.mesh = rb
		road.set_surface_override_material(0, road_mat)
		road.position = cfg.pos
		_world_node.add_child(road)


func build_village() -> void:
	if _layout.is_empty():
		generate_layout(0)
	# Всё размещение уже решено в раскладке — здесь только инстанциирование.
	for house: Dictionary in _layout["houses"]:
		_build_house(house["pos"], house["yaw"])

	# --- Фонарные столбы вдоль обочин. Реальный OmniLight3D — только у трёх
	# столбов (фиксированный бюджет света), остальные — emissive-суррогат:
	# шар остаётся ярким и его подхватывает Glow, но свет в кластеризации
	# Forward+ не тратится.
	for lamp: Dictionary in _layout["lamps"]:
		_build_lamp(lamp["pos"], lamp["light"])

	# --- Костры в бочках — тёплые пятна света среди холода. Реальный огонь
	# зажигаем у одного костра (бюджет света), у остальных — тлеющие угли.
	for fire: Dictionary in _layout["fires"]:
		_build_fire_barrel(fire["pos"], fire["light"])

	# Деревья и забор собираются через MultiMesh в build_terrain().

	# --- Ящики у изб.
	for crate: Vector3 in _layout["crates"]:
		_build_crate(crate)
	
	# --- Дополнительные детали: камни, брёвна, мусор
	_build_rock_cluster(_layout["rock_cluster"])
	_build_log_pile(Vector3(-10, 0, 0))
	_build_debris(Vector3(4, 0, 7))

	# --- Утварь деревни: колодец-ориентир, указатели у дорог, бочки, стога и
	# телега. Позиции пришли из generate_layout(): без пересечений с избами,
	# дорогами и столбами. Крупные предметы получают коллизию, мелочь — нет.
	_build_well(_layout["well"])
	for sign: Dictionary in _layout["signposts"]:
		_build_signpost(sign["pos"], sign["yaw"])
	for cluster: Vector3 in _layout["barrel_clusters"]:
		_build_barrel_cluster(cluster)
	for hay: Dictionary in _layout["haystacks"]:
		_build_haystack(hay["pos"], hay["radius"], hay["height"])
	var cart: Dictionary = _layout["cart"]
	_build_cart(cart["pos"], cart["yaw"])


func _build_house(pos: Vector3, yaw: float) -> void:
	# Есть модель из набора — ставим её; нет — остаётся процедурная изба ниже.
	if _spawn_prop_model(&"house", pos, yaw):
		return
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	_world_node.add_child(body)

	var wall_mat := _get_or_create_material(&"house_wall", Color(0.32, 0.26, 0.19), 0.9)
	var roof_mat := _get_or_create_material(&"house_roof", Color(0.24, 0.23, 0.22), 0.7)

	# Стены.
	var walls := MeshInstance3D.new()
	var wb := BoxMesh.new()
	wb.size = Vector3(4.2, 2.6, 3.6)
	walls.mesh = wb
	walls.set_surface_override_material(0, wall_mat)
	walls.position.y = 1.3
	body.add_child(walls)
	# Крыша (низкополигональная призма).
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(4.6, 1.4, 4.0)
	roof.mesh = prism
	roof.set_surface_override_material(0, roof_mat)
	roof.position.y = 2.9
	body.add_child(roof)
	# Свет в окне — жёлтый прямоугольник с эмиссией.
	var win_mat := _get_or_create_material(&"house_window", Color(1.0, 0.8, 0.45),
			1.0, 0.0, Color(1.0, 0.7, 0.35), 2.0)
	var win := MeshInstance3D.new()
	var wnb := BoxMesh.new()
	wnb.size = Vector3(0.55, 0.5, 0.05)
	win.mesh = wnb
	win.set_surface_override_material(0, win_mat)
	win.position = Vector3(0.0, 1.4, -1.81)
	body.add_child(win)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.6, 3.4, 4.0)
	col.shape = shape
	col.position.y = 1.7
	body.add_child(col)


const OMNI_FADE_BEGIN: float = 22.0
const OMNI_FADE_LENGTH: float = 8.0


func _configure_omni(light: OmniLight3D) -> void:
	"""
	Применяет distance-fade: когда игрок дальше 22 м — свет полностью гасится.
	Forward+ всё равно платит за каждый свет, пересёкший фрагмент;
	без fade трава/земля в 12 м от фонаря «видят» его на экране,
	хотя игрок его не различает. Fade экономит 3–6 мс фрагментного шейдера.
	"""
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = OMNI_FADE_BEGIN
	light.distance_fade_length = OMNI_FADE_LENGTH


## with_light=false — emissive-суррогат без OmniLight3D: яркий шар-«ртуть»
## остаётся (Glow его подхватывает), но объект не занимает свет в кластеризации
## forward+. В деревне реальный свет — только у трёх ключевых фонарей, по одному
## на каждый подход (см. build_village).
func _build_lamp(pos: Vector3, with_light: bool = true) -> void:
	var pole := StaticBody3D.new()
	pole.position = pos
	_world_node.add_child(pole)

	var metal := _get_or_create_material(&"lamp_metal", Color(0.16, 0.17, 0.19), 0.5, 0.7)

	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.1
	cm.height = 3.4
	cm.radial_segments = 8
	shaft.mesh = cm
	shaft.set_surface_override_material(0, metal)
	shaft.position.y = 1.7
	pole.add_child(shaft)

	# Лампа-шар с эмиссией.
	var lamp_mat := _get_or_create_material(&"lamp_glow", Color(0.95, 0.9, 0.6),
			1.0, 0.0, Color(0.9, 0.85, 0.5), 3.0)
	var lamp := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.22
	sp.height = 0.44
	sp.radial_segments = 6
	sp.rings = 4
	lamp.mesh = sp
	lamp.set_surface_override_material(0, lamp_mat)
	lamp.position.y = 3.35
	pole.add_child(lamp)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 3.4
	shape.radius = 0.15
	col.shape = shape
	col.position.y = 1.7
	pole.add_child(col)

	# Ртутный свет — холодно-зелёный, мигающий. ТЕНИ ВЫКЛЮЧЕНЫ: теневые куб-мапы
	# омни-светов удваивают геометрию и дают артефактные полосы — глубину дают
	# SSAO и единственная тень луны.
	# with_light=false: столб остаётся видимым (эмиссивный шар + Glow), но без
	# OmniLight3D — так бюджет источников света остаётся под контролем на слабом железе.
	if with_light:
		var light := OmniLight3D.new()
		light.light_color = Color(0.78, 0.88, 0.66)
		light.light_energy = 4.5
		light.omni_range = 13.0
		light.shadow_enabled = false
		# Умеренная инжекция в туман: soft God Rays БЕЗ белых полос-артефактов
		# (завышенный light_volumetric_fog_energy даёт хаотичную сетку линий).
		light.light_volumetric_fog_energy = 0.6
		light.position.y = 3.4
		pole.add_child(light)
		_configure_omni(light)
		_lamp_lights.append(light)


## with_light=false — только emissive-угли (Glow + тёплое зарево без OmniLight3D).
## В деревне реальный огонь горит у одной ключевой бочки (см. build_village).
func _build_fire_barrel(pos: Vector3, with_light: bool = true) -> void:
	var barrel := StaticBody3D.new()
	barrel.position = pos
	_world_node.add_child(barrel)

	var rust := _get_or_create_material(&"barrel_rust", Color(0.3, 0.2, 0.14), 0.8, 0.6)

	var b := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.45
	bm.bottom_radius = 0.45
	bm.height = 0.95
	bm.radial_segments = 8
	b.mesh = bm
	b.set_surface_override_material(0, rust)
	b.position.y = 0.48
	barrel.add_child(b)

	# Тлеющие угли.
	var ember := MeshInstance3D.new()
	var es := SphereMesh.new()
	es.radius = 0.18
	es.height = 0.36
	es.radial_segments = 6
	es.rings = 3
	var ember_mat := _get_or_create_material(&"barrel_ember", Color(1.0, 0.45, 0.1),
			1.0, 0.0, Color(1.0, 0.4, 0.08), 3.0)
	ember.mesh = es
	ember.set_surface_override_material(0, ember_mat)
	ember.position.y = 1.0
	barrel.add_child(ember)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 0.95
	shape.radius = 0.45
	col.shape = shape
	col.position.y = 0.48
	barrel.add_child(col)

	# with_light=false: угли остаются эмиссивными (Glow даёт зарево), но свет в
	# кластеризации не тратится — бюджет источников держим под 60 FPS на слабом железе.
	if with_light:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.58, 0.22)
		light.light_energy = 5.5
		light.omni_range = 11.0
		light.shadow_enabled = false
		# Умеренная инжекция: мягкие лучи костра без артефактов тумана.
		light.light_volumetric_fog_energy = 0.4
		light.position.y = 1.1
		barrel.add_child(light)
		_configure_omni(light)
		_lamp_lights.append(light)


## Коммит массива трансформов в один MultiMeshInstance3D (1 draw call вместо N).
## visibility_range_end — дистанция, за которой рендерер выбрасывает инстансы.
## Экономит primitives/DC на траве, камнях, деревьях, которые всё равно не видны.
func _commit_multimesh(base_mesh: PrimitiveMesh, transforms: Array[Transform3D],
		visibility_range_end: float = 0.0, visibility_range_margin: float = 0.0) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = base_mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if visibility_range_end > 0.0:
		mmi.visibility_range_end = visibility_range_end
		mmi.visibility_range_end_margin = visibility_range_margin
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_world_node.add_child(mmi)


func _build_crate(pos: Vector3) -> void:
	var crate := StaticBody3D.new()
	crate.position = pos
	_world_node.add_child(crate)
	var wood := _get_or_create_material(&"crate_wood", Color(0.3, 0.21, 0.12))
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.9, 0.9)
	m.mesh = bm
	m.set_surface_override_material(0, wood)
	m.position.y = 0.45
	crate.add_child(m)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 0.9, 0.9)
	col.shape = shape
	col.position.y = 0.45
	crate.add_child(col)


# ------------------------------------------------------------------ дополнительные детали деревни

func _build_rock_cluster(pos: Vector3) -> void:
	"""Группа камней разного размера."""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pos)
	for i in range(3):
		var rock := StaticBody3D.new()
		var offset := Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
		rock.position = pos + offset
		_world_node.add_child(rock)
		
		var mat := _get_or_create_material(
			StringName("rock_%s_%d" % [str(pos), i]),
			Color(0.28 + rng.randf() * 0.08, 0.27 + rng.randf() * 0.06, 0.25 + rng.randf() * 0.05),
			0.95
		)
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var s := rng.randf_range(0.2, 0.5)
		sm.radius = s
		sm.height = s * 0.7
		sm.radial_segments = 5
		sm.rings = 3
		m.mesh = sm
		m.set_surface_override_material(0, mat)
		m.position.y = s * 0.35
		m.rotation.z = rng.randf_range(-0.3, 0.3)
		rock.add_child(m)
		
		var col := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = s * 0.8
		col.shape = shape
		col.position.y = s * 0.35
		rock.add_child(col)


func _build_log_pile(pos: Vector3) -> void:
	"""Стопка брёвен."""
	var wood_mat := _get_or_create_material(&"log_wood", Color(0.28, 0.2, 0.12), 1.0)
	for i in range(3):
		var log := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.15
		cyl.bottom_radius = 0.15
		cyl.height = 2.0
		log.mesh = cyl
		log.set_surface_override_material(0, wood_mat)
		log.position = Vector3(pos.x, 0.15 + i * 0.25, pos.z)
		log.rotation.z = PI * 0.5
		log.rotation.y = i * 0.3
		_world_node.add_child(log)


func _build_debris(pos: Vector3) -> void:
	"""Разбросанный мусор: щепки, ветки."""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pos) + 999
	for i in range(5):
		var debris := MeshInstance3D.new()
		var box := BoxMesh.new()
		var s := rng.randf_range(0.05, 0.15)
		box.size = Vector3(s * rng.randf_range(1.0, 3.0), s * 0.3, s * rng.randf_range(1.0, 2.0))
		box.material = _get_or_create_material(
			StringName("debris_%s_%d" % [str(pos), i]),
			Color(0.25 + rng.randf() * 0.1, 0.18 + rng.randf() * 0.08, 0.1 + rng.randf() * 0.05),
			1.0
		)
		debris.mesh = box
		var offset := Vector3(rng.randf_range(-1.5, 1.5), s * 0.15, rng.randf_range(-1.5, 1.5))
		debris.position = pos + offset
		debris.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0, TAU), rng.randf_range(-0.5, 0.5))
		_world_node.add_child(debris)


# ------------------------------------------------------------------ готовые 3D-модели (шов под подмену)

## Соответствие «логический проп → файл модели». Пустая строка означает, что проп
## строится процедурно, как раньше: файлов в проекте пока нет, поэтому поведение
## деревни не меняется до тех пор, пока путь здесь не заполнен.
## Куда класть файлы, какие нужны масштаб и опции импорта — docs/3d-asset-ingestion.md.
const PROP_MODELS := {
	&"house": "",
	&"well": "",
	&"barrel": "",
	&"cart": "",
}

## Одноразовые уведомления об отсутствующих моделях: без флага предупреждение
## печаталось бы на каждый экземпляр пропа — в деревне их больше десятка.
static var _reported_missing_models: Dictionary = {}


## Ставит готовую модель вместо процедурной геометрии и сажает её на пол.
## Возвращает false, если модели нет или её не удалось загрузить, — тогда
## вызывающий строит процедурный вариант.
func _spawn_prop_model(key: StringName, pos: Vector3, yaw: float, with_collider: bool = true) -> bool:
	var path: String = PROP_MODELS.get(key, "")
	if path.is_empty():
		return false
	if not ResourceLoader.exists(path):
		if not _reported_missing_models.has(key):
			_reported_missing_models[key] = true
			print("[WorldBuilder] модель пропа '%s' не найдена (%s) — строится процедурная версия" % [key, path])
		return false

	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return false
	var model: Node3D = scene.instantiate() as Node3D
	if model == null:
		return false

	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.add_child(model)
	_world_node.add_child(body)

	# Точка опоры у экспортированных моделей почти всегда в центре, поэтому без
	# этой правки модель ушла бы под землю на половину высоты. Опускаем её по
	# фактическим габаритам мешей — чужие pivot'ы перестают быть проблемой уровня.
	var bounds := _node_aabb(model)
	model.position.y -= bounds.position.y

	if with_collider:
		var size := bounds.size
		if size.x > 0.01 and size.z > 0.01:
			var col := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			# 0.9 по горизонтали: модель не должна цеплять игрока за воздух вокруг себя.
			shape.size = Vector3(maxf(size.x * 0.9, 0.2), maxf(size.y, 0.2), maxf(size.z * 0.9, 0.2))
			col.shape = shape
			col.position.y = size.y * 0.5
			body.add_child(col)
	return true


## Габаритный ящик всех мешей узла в системе координат этого узла. Считаем по
## восьми углам: трансформация AABB не даёт ящика, выровненного по осям мира.
func _node_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var has_points := false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := node as MeshInstance3D
		if mesh_inst.mesh == null:
			continue
		var rel: Transform3D = root.global_transform.affine_inverse() * mesh_inst.global_transform
		var local_box := mesh_inst.get_aabb()
		for i in 8:
			var point: Vector3 = rel * local_box.get_endpoint(i)
			if has_points:
				result = result.expand(point)
			else:
				result = AABB(point, Vector3.ZERO)
				has_points = true
	return result


# ------------------------------------------------------------------ утварь деревни

## Мелкая деталь: коробка с готовым материалом внутри уже созданного узла.
func _add_box_visual(parent: Node3D, size: Vector3, at: Vector3, mat: Material, yaw: float = 0.0) -> void:
	var inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	inst.mesh = box
	inst.set_surface_override_material(0, mat)
	inst.position = at
	inst.rotation.y = yaw
	parent.add_child(inst)


## Мелкая деталь: цилиндр с готовым материалом внутри уже созданного узла.
func _add_cylinder_visual(parent: Node3D, top_r: float, bottom_r: float, height: float,
		segments: int, at: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bottom_r
	cyl.height = height
	cyl.radial_segments = segments
	inst.mesh = cyl
	inst.set_surface_override_material(0, mat)
	inst.position = at
	inst.rotation = rot
	parent.add_child(inst)


## Простой цилиндрический коллайдер: крупный предмет не должен пропускать игрока сквозь себя.
func _add_cylinder_collider(parent: Node3D, radius: float, height: float, at: Vector3,
		rot: Vector3 = Vector3.ZERO) -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	col.position = at
	col.rotation = rot
	parent.add_child(col)


## Колодец: ориентир в центре деревни — сруб, ворот на столбах и крыша.
func _build_well(pos: Vector3) -> void:
	if _spawn_prop_model(&"well", pos, 0.0):
		return
	var body := StaticBody3D.new()
	body.position = pos
	_world_node.add_child(body)

	var wood := _get_or_create_material(&"well_wood", Color(0.26, 0.19, 0.12), 1.0)
	var roof_mat := _get_or_create_material(&"well_roof", Color(0.21, 0.2, 0.19), 0.8)
	var metal := _get_or_create_material(&"well_metal", Color(0.18, 0.19, 0.21), 0.5, 0.7)

	# Сруб: три венца, каждый чуть провёрнут — колодец не читается одним кубом.
	for i in range(3):
		_add_box_visual(body, Vector3(1.4, 0.18, 1.4), Vector3(0.0, 0.12 + i * 0.24, 0.0),
				wood, (i % 2) * 0.09)

	# Столбы ворота и двускатная крыша.
	for x in [-0.6, 0.6]:
		_add_box_visual(body, Vector3(0.12, 1.2, 0.12), Vector3(x, 1.0, 0.0), wood)
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(1.9, 0.5, 1.1)
	roof.mesh = prism
	roof.set_surface_override_material(0, roof_mat)
	roof.position.y = 1.85
	body.add_child(roof)

	# Ворот: горизонтальный цилиндр между столбами плюс рукоятка сбоку.
	_add_cylinder_visual(body, 0.07, 0.07, 1.2, 6, Vector3(0.0, 1.35, 0.0), metal,
			Vector3(0.0, 0.0, PI * 0.5))
	_add_cylinder_visual(body, 0.05, 0.05, 0.4, 6, Vector3(0.75, 1.35, 0.0), metal)

	_add_cylinder_collider(body, 0.85, 1.1, Vector3(0.0, 0.55, 0.0))


## Указатель у дороги: столб и две доски, развёрнутые в разные стороны.
func _build_signpost(pos: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	_world_node.add_child(body)

	var wood := _get_or_create_material(&"signpost_wood", Color(0.3, 0.22, 0.13), 1.0)
	var board_mat := _get_or_create_material(&"signpost_board", Color(0.35, 0.26, 0.16), 1.0)

	_add_box_visual(body, Vector3(0.12, 2.0, 0.12), Vector3(0.0, 1.0, 0.0), wood)
	# Доски смещены вбок от столба и повёрнуты крест-накрест: читается развилка,
	# а не один флажок на палке.
	_add_box_visual(body, Vector3(0.9, 0.22, 0.06), Vector3(0.35, 1.72, 0.0), board_mat)
	_add_box_visual(body, Vector3(0.06, 0.22, 0.9), Vector3(0.0, 1.45, -0.35), board_mat)

	_add_cylinder_collider(body, 0.14, 2.0, Vector3(0.0, 1.0, 0.0))


## Стог сена: цилиндр с конусной вершиной — дешёвая вариативность силуэта на периферии.
func _build_haystack(pos: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	_world_node.add_child(body)

	var hay := _get_or_create_material(&"haystack", Color(0.42, 0.34, 0.16), 1.0)
	_add_cylinder_visual(body, radius, radius * 1.05, height * 0.7, 8,
			Vector3(0.0, height * 0.35, 0.0), hay)
	_add_cylinder_visual(body, 0.05, radius, height * 0.35, 8,
			Vector3(0.0, height * 0.875, 0.0), hay)
	_add_cylinder_collider(body, radius * 0.95, height, Vector3(0.0, height * 0.5, 0.0))


## Бочки: две стоят, одна лежит. Материалы общие, поэтому кластер стоит 3 объекта,
## а не три набора ресурсов.
func _build_barrel_cluster(pos: Vector3) -> void:
	# Модель бочки: те же три точки кластера, но экземплярами с разным поворотом.
	if _spawn_prop_model(&"barrel", pos, 0.0):
		_spawn_prop_model(&"barrel", pos + Vector3(0.75, 0.0, 0.3), 1.9)
		_spawn_prop_model(&"barrel", pos + Vector3(0.35, 0.0, -0.85), 0.7)
		return
	var wood := _get_or_create_material(&"barrel_wood", Color(0.31, 0.2, 0.11), 1.0)
	var hoop := _get_or_create_material(&"barrel_hoop", Color(0.19, 0.2, 0.22), 0.5, 0.7)

	for cfg in [
		{ "off": Vector3(0.0, 0.0, 0.0), "lying": false },
		{ "off": Vector3(0.75, 0.0, 0.3), "lying": false },
		{ "off": Vector3(0.35, 0.0, -0.85), "lying": true },
	]:
		var barrel := StaticBody3D.new()
		barrel.position = pos + cfg.off
		_world_node.add_child(barrel)

		var lying: bool = cfg.lying
		# Лежащая бочка — тот же цилиндр, повёрнутый на бок: новых ресурсов ноль,
		# а силуэт отличается, поэтому кластер не выглядит копипастой.
		var mesh_rot := Vector3(0.0, 0.0, PI * 0.5) if lying else Vector3.ZERO
		var mesh_at := Vector3(0.0, 0.3, 0.0) if lying else Vector3(0.0, 0.45, 0.0)
		_add_cylinder_visual(barrel, 0.3, 0.3, 0.9, 8, mesh_at, wood, mesh_rot)
		# Обруч смещён вдоль оси бочки: у лежащей — по X, у стоящей — по Y.
		var hoop_at := mesh_at + (Vector3(0.22, 0.0, 0.0) if lying else Vector3(0.0, 0.2, 0.0))
		_add_cylinder_visual(barrel, 0.32, 0.32, 0.06, 8, hoop_at, hoop, mesh_rot)
		_add_cylinder_collider(barrel, 0.32, 0.9, mesh_at, mesh_rot)


## Телега: кузов, борта, четыре колеса и оглобли — единственный крупный «сюжетный» предмет.
func _build_cart(pos: Vector3, yaw: float) -> void:
	if _spawn_prop_model(&"cart", pos, yaw):
		return
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	_world_node.add_child(body)

	var wood := _get_or_create_material(&"cart_wood", Color(0.29, 0.2, 0.12), 1.0)
	var metal := _get_or_create_material(&"cart_metal", Color(0.2, 0.21, 0.23), 0.6, 0.5)

	_add_box_visual(body, Vector3(1.2, 0.25, 2.3), Vector3(0.0, 0.65, 0.0), wood)
	_add_box_visual(body, Vector3(0.08, 0.35, 2.3), Vector3(-0.6, 0.9, 0.0), wood)
	_add_box_visual(body, Vector3(0.08, 0.35, 2.3), Vector3(0.6, 0.9, 0.0), wood)
	_add_box_visual(body, Vector3(1.2, 0.35, 0.08), Vector3(0.0, 0.9, 1.15), wood)
	# Оглобли уходят вперёд по -Z — в сторону движения телеги.
	for x in [-0.35, 0.35]:
		_add_box_visual(body, Vector3(0.08, 0.08, 1.4), Vector3(x, 0.6, -1.6), wood)
	for z in [-0.75, 0.75]:
		for x in [-0.68, 0.68]:
			_add_cylinder_visual(body, 0.45, 0.45, 0.1, 10, Vector3(x, 0.45, z), metal,
					Vector3(0.0, 0.0, PI * 0.5))

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 1.1, 2.4)
	col.shape = shape
	col.position.y = 0.55
	body.add_child(col)


# ------------------------------------------------------------------ рельеф и растительность

const WIND_SHADER := preload("res://shaders/wind.gdshader")


## Материал с вершинным шейдером ветра — живые кроны и трава вместо кладбища геометрии.
func _make_wind_material(base_color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WIND_SHADER
	mat.set_shader_parameter("albedo", base_color)
	return mat


func build_terrain() -> void:
	# Холмы — перепады высот (крупные объекты, остаются отдельными мешами).
	for hill: Dictionary in _layout["hills"]:
		_build_hill(hill["pos"], hill["radius"], hill["height"], hill["color"])

	var rng := RandomNumberGenerator.new()
	# Сид продолжает последовательность раскладки: у каждого мира свои камни/трава.
	rng.seed = _rng.randi()

	# --- Камни: 1 MultiMesh вместо 16 MeshInstance3D.
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 2.0
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 5
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.25, 0.26, 0.28)
	rock_mat.roughness = 0.95
	for i in range(16):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(4.0, 20.0)
		var p := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		# Камни не ставим на поляну спавна, дороги и места построек.
		if not _is_free(p, 1.0, 0.2):
			continue
		var r := rng.randf_range(0.35, 1.1)
		var b := Basis.IDENTITY.rotated(Vector3.UP, rng.randf_range(-PI, PI))
		b = b.scaled(Vector3(r, r * 0.7, r))
		_rock_transforms.append(Transform3D(b, p + Vector3(0, r * 0.7, 0)))
	_commit_multimesh(rock_mesh, _rock_transforms, 45.0, 6.0)

	# --- Трава: 1 MultiMesh вместо 144 лезвий (шейдер ветра работает в MultiMesh).
	var blade_mesh := CylinderMesh.new()
	blade_mesh.top_radius = 0.015
	blade_mesh.bottom_radius = 0.035
	blade_mesh.height = 0.8
	blade_mesh.radial_segments = 5
	var grass_mat := _make_wind_material(Color(0.12, 0.22, 0.11))
	for i in range(36):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(2.0, 24.0)
		var px := cos(ang) * rad
		var pz := sin(ang) * rad
		var s := rng.randf_range(0.5, 1.3)
		for b_i in range(4):
			var bh := rng.randf_range(0.6, 1.25) / 0.8
			var bb := Basis.IDENTITY.rotated(Vector3.RIGHT, rng.randf_range(-0.22, 0.22))
			bb = bb.rotated(Vector3.FORWARD, rng.randf_range(-0.28, 0.28))
			bb = bb.scaled(Vector3(s, bh, s))
			var bp := Vector3(px + rng.randf_range(-0.25, 0.25), bh * 0.4, pz + rng.randf_range(-0.25, 0.25))
			_grass_transforms.append(Transform3D(bb, bp))
	_commit_multimesh(blade_mesh, _grass_transforms, 22.0, 4.0)

	# --- Скалы: 1 MultiMesh + коллизии-оболочки на периметре карты.
	var cliff_mesh := SphereMesh.new()
	cliff_mesh.radius = 4.0
	cliff_mesh.height = 8.0
	cliff_mesh.radial_segments = 7
	cliff_mesh.rings = 3
	var cliff_mat := StandardMaterial3D.new()
	cliff_mat.albedo_color = Color(0.16, 0.17, 0.19)
	cliff_mat.roughness = 1.0
	for i in range(14):
		var ang := TAU * float(i) / 14.0
		var p := Vector3(cos(ang) * 41.0, 0.0, sin(ang) * 41.0)
		var h := rng.randf_range(2.5, 4.5)
		var b := Basis(Vector3.UP, ang).scaled(Vector3(1.4, 1.0, 0.8))
		_cliff_transforms.append(Transform3D(b, p + Vector3(0, h * 0.4, 3.5)))
		var sb := StaticBody3D.new()
		sb.position = p + Vector3(0, h * 0.4, 3.5)
		sb.rotation.y = ang
		_world_node.add_child(sb)
		var col := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = 4.0
		col.shape = shape
		col.scale = Vector3(1.4, 1.0, 0.8)
		sb.add_child(col)
	_commit_multimesh(cliff_mesh, _cliff_transforms, 120.0, 15.0)

	# --- Деревья: 2 MultiMesh (стволы + кроны) и капсульные коллизии стволов.
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 2.2
	trunk_mesh.radial_segments = 8
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.2, 0.13, 0.08)
	trunk_mat.roughness = 1.0
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.25
	crown_mesh.height = 2.2
	crown_mesh.radial_segments = 6
	crown_mesh.rings = 4
	var leaf_mat := _make_wind_material(Color(0.1, 0.19, 0.12))
	crown_mesh.material = leaf_mat
	for t: Vector3 in _layout["trees"]:
		var s := rng.randf_range(0.8, 1.5)
		_tree_trunks.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(t.x, 1.1 * s, t.z)))
		_tree_crowns.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s * 0.85, s)), Vector3(t.x, 3.0 * s, t.z)))
		var sb := StaticBody3D.new()
		sb.position = t
		_world_node.add_child(sb)
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.height = 3.4 * s
		shape.radius = 0.9 * s
		col.shape = shape
		col.position.y = 1.7 * s
		sb.add_child(col)
	_commit_multimesh(trunk_mesh, _tree_trunks, 65.0, 10.0)
	_commit_multimesh(crown_mesh, _tree_crowns, 65.0, 10.0)

	# --- Забор: рейки одним MultiMesh (коллизии остаются у земли).
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(3.2, 0.08, 0.1)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.24, 0.17, 0.1)
	wood.roughness = 1.0
	var fence_side: int = int(_layout.get("fence_side", 0))
	for i in range(-12, 13, 3):
		if i == 0:
			continue
		for y in [0.5, 1.0, 1.5]:
			var rail_basis: Basis = Basis.IDENTITY
			var rail_pos: Vector3 = Vector3(float(i), y, 12.0)
			match fence_side:
				1:
					rail_pos = Vector3(float(i), y, -12.0)
				2:
					rail_basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
					rail_pos = Vector3(12.0, y, float(i))
				3:
					rail_basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
					rail_pos = Vector3(-12.0, y, float(i))
			_fence_rails.append(Transform3D(rail_basis, rail_pos))
	_commit_multimesh(rail_mesh, _fence_rails, 35.0, 5.0)


func _build_hill(pos: Vector3, radius: float, height: float, col: Color) -> void:
	var hill := StaticBody3D.new()
	hill.position = pos
	_world_node.add_child(hill)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 1.0
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = height * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	sm.material = mat
	m.mesh = sm
	m.position.y = height * 0.45
	hill.add_child(m)
	var col3 := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius * 0.95
	col3.shape = shape
	col3.position.y = height * 0.45
	hill.add_child(col3)


## Подложка коллизий для GPU-частиц: кубические осколки отскакивают от пола
## силами видеокарты (ParticleProcessMaterial.COLLISION_RIGID) — Physics Overload
## от CPU-линков RigidBody3D полностью исключён.
func setup_gpu_particle_collisions() -> void:
	var gpu_col := GPUParticlesCollisionBox3D.new()
	gpu_col.name = "GlobalVoxelParticleCollision"
	gpu_col.size = Vector3(95.0, 2.0, 95.0)
	gpu_col.position = Vector3(0.0, -1.0, 0.0)
	_world_node.add_child(gpu_col)
