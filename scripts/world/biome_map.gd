extends RefCounted
## ============================================================================
## BIOME MAP — раскладка зон по docs/map_expansion_plan.md (вариант B).
## Карта зон: 180×180 м (±90), сетка 3×3 с границами ±30, плюс кольцо
## периметра 75..90 (15 м). Границы искажены доменным шумом (FastNoiseLite)
## и размыты на 8–12 м — «квадратных границ» нет.
##
## Зоны (по плану):
##   центр            → VILLAGE (S0, старт)
##   север            → FOREST  (S1)      восток → RUINS (S2)
##   юг               → SWAMP   (S3)      запад  → FIELDS (S4)
##   северо-запад     → GORGE   (S5)
##   СВ / ЮВ / ЮЗ     → переходные углы (S6/S7/S8): смесь двух соседей
##   за 75 м          → PERIMETER (P): дальний фон, редкие силуэты, 0 света
##
## За пределами ±75 мир НЕ обрывается: чанки продолжают генерироваться, но
## скудно (дальний фон). Это осознанный компромисс между фиксированной
## картой плана и бесконечным чанковым миром (обоснование — в отчёте).
##
## Всё выводится из сида мира: два независимых стримера дают идентичную карту.
## ============================================================================

enum Zone {
	VILLAGE,
	FOREST,
	RUINS,
	SWAMP,
	FIELDS,
	GORGE,
	CORNER_NE,
	CORNER_SE,
	CORNER_SW,
	PERIMETER,
}

const ZONE_NAMES: Array[String] = [
	"village", "forest", "ruins", "swamp", "fields", "gorge",
	"corner_ne", "corner_se", "corner_sw", "perimeter",
]

## Цвета зон — только для debug-оверлея, в геймплее не используются.
const ZONE_COLORS: Array[Color] = [
	Color(0.79, 0.64, 0.15),   # village — золото
	Color(0.18, 0.42, 0.24),   # forest  — тёмно-зелёный
	Color(0.54, 0.56, 0.61),   # ruins   — холодный камень
	Color(0.29, 0.36, 0.23),   # swamp   — болотная зелень
	Color(0.73, 0.64, 0.36),   # fields  — солома
	Color(0.37, 0.4, 0.44),    # gorge   — тёмный камень
	Color(0.33, 0.47, 0.4),    # corner NE (forest→ruins)
	Color(0.41, 0.46, 0.42),   # corner SE (ruins→swamp)
	Color(0.5, 0.5, 0.3),      # corner SW (swamp→fields)
	Color(0.12, 0.14, 0.18),   # perimeter — дальний фон
]

## Геометрия карты (метры, координаты мира).
const CORE_HALF: float = 30.0          # ядро деревни ±30
const PERIMETER_INNER: float = 75.0    # кольцо периметра 75..90 (15 м)
## Ширина перехода зон (план: 8–12 м).
const TRANSITION_WIDTH: float = 10.0
## Амплитуда искажения границ шумом — «никаких квадратных границ».
const BORDER_WARP: float = 6.0

## Плотность объектов на чанк для каждого типа зоны. Это ровно те параметры,
## которые понимает текущий стример; интерфейс под будущие генераторы зон —
## добавить ключи в профиль, остальное не меняется.
const BASE_PROFILES := {
	Zone.VILLAGE: {
		# Дома в S0 строит WorldBuilder (ручная раскладка), поэтому чанковый
		# стример их не дублирует. Свет деревни — четыре фонаря/костра раскладки,
		# поэтому light_chance 0: иначе на 4 чанка деревни пришлось бы 4 лишних омни.
		"trees": 12, "rocks": 4, "houses": 0, "campfires": 1,
		"lanterns": 2, "crates": 1, "light_chance": 0.0,
	},
	Zone.FOREST: {
		"trees": 26, "rocks": 5, "houses": 0, "campfires": 0,
		"lanterns": 0, "crates": 0, "light_chance": 0.1,
		"oaks": 3, "logs": 1, "windfall": 1,
	},
	Zone.RUINS: {
		"trees": 5, "rocks": 16, "houses": 1, "campfires": 0,
		"lanterns": 0, "crates": 1, "light_chance": 0.5,
		"columns": 7, "rubble": 8, "arches": 1,
	},
	Zone.SWAMP: {
		"trees": 9, "rocks": 6, "houses": 0, "campfires": 1,
		"lanterns": 0, "crates": 0, "light_chance": 0.5,
		"reeds": 22, "puddles": 4, "snags": 3, "boardwalks": 1,
		"mist": 2,
	},
	Zone.FIELDS: {
		"trees": 4, "rocks": 9, "houses": 0, "campfires": 0,
		"lanterns": 0, "crates": 0, "light_chance": 0.15,
		"grass": 16, "fences": 2,
	},
	Zone.GORGE: {
		"trees": 3, "rocks": 26, "houses": 0, "campfires": 0,
		"lanterns": 0, "crates": 0, "light_chance": 0.05,
		"boulders": 9,
	},
	Zone.PERIMETER: {
		"trees": 3, "rocks": 3, "houses": 0, "campfires": 0,
		"lanterns": 0, "crates": 0, "light_chance": 0.0,
	},
}

var world_seed: int = 0
var _noise_x := FastNoiseLite.new()
var _noise_z := FastNoiseLite.new()
## Кэш профилей по зоне: углы — смесь двух соседей, а сам микс словарей
## на каждом сэмпле стоит дорого (замер: 10 000 вызовов без кэша — 1.3 с).
var _zone_profiles: Dictionary = {}


## Настроить карту под сид мира. Вызывается ОДИН раз до любых запросов.
func setup(seed_value: int) -> void:
	world_seed = seed_value
	_noise_x.seed = seed_value * 7919 + 13
	_noise_x.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_x.frequency = 0.035
	_noise_x.fractal_octaves = 2
	_noise_z.seed = seed_value * 104729 - 7
	_noise_z.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_z.frequency = 0.035
	_noise_z.fractal_octaves = 2
	_zone_profiles.clear()


## Геометрическая зона без шума (чистая сетка плана). Нужна для якорных
## проверок и для поиска соседа через границу.
static func geometric_zone(x: float, z: float) -> int:
	if maxf(absf(x), absf(z)) > PERIMETER_INNER:
		return Zone.PERIMETER
	var ix: int = 0 if x < -CORE_HALF else (2 if x > CORE_HALF else 1)
	var iz: int = 0 if z < -CORE_HALF else (2 if z > CORE_HALF else 1)
	match Vector2i(ix, iz):
		Vector2i(1, 1):
			return Zone.VILLAGE
		Vector2i(1, 0):
			return Zone.FOREST
		Vector2i(1, 2):
			return Zone.SWAMP
		Vector2i(2, 1):
			return Zone.RUINS
		Vector2i(0, 1):
			return Zone.FIELDS
		Vector2i(0, 0):
			return Zone.GORGE
		Vector2i(2, 0):
			return Zone.CORNER_NE
		Vector2i(2, 2):
			return Zone.CORNER_SE
		Vector2i(0, 2):
			return Zone.CORNER_SW
	return Zone.PERIMETER


## Сэмпл в точке мира: зона + сосед по ближайшей границе + коэффициент
## перехода 0..1 (0 — глубина зоны, 1 — ровно на границе).
func sample(x: float, z: float) -> Dictionary:
	var wx: float = x + _noise_x.get_noise_2d(x, z) * BORDER_WARP
	var wz: float = z + _noise_z.get_noise_2d(x, z) * BORDER_WARP
	var zone: int = geometric_zone(wx, wz)
	var blend: int = -1
	var t: float = 0.0
	var dist: float = _distance_to_border(wx, wz)
	var half_width: float = TRANSITION_WIDTH * 0.5
	if dist < half_width:
		t = 1.0 - dist / half_width
		blend = _neighbor_zone(wx, wz, zone)
	return { "zone": zone, "blend": blend, "t": clampf(t, 0.0, 1.0) }


func biome_at(x: float, z: float) -> int:
	return int(sample(x, z)["zone"])


## =============================================================== рельеф ущелья
## Чистая функция (x, z) → Δвысоты для S5. Единственный источник правды
## остаётся у WinterTerrain.height_at: модификатор запекается в heightfield
## при генерации и в рантайме ничего не стоит.
## Геометрия: траншея вдоль оси X с бортами + затухание к нулю ЗА 12 м до
## границ зоны (иначе на стыке S5/S4 был бы обрыв).
const GORGE_AXIS_Z: float = -55.0      # ось ущелья (северо-западная четверть)
const GORGE_FLOOR: float = -4.0        # глубина днища
const GORGE_RIM: float = 5.0           # подъём бортов над рельефом
const GORGE_BORDER_FADE: float = 12.0  # затухание у границ зоны, м


func gorge_height(x: float, z: float) -> float:
	var mask: float = gorge_mask(x, z)
	if mask <= 0.0:
		return 0.0
	# Ось слегка извивается шумом того же сида — ущелье не «линейка».
	var axis_z: float = GORGE_AXIS_Z + _noise_z.get_noise_2d(x, 0.0) * 8.0
	var d: float = absf(z - axis_z)
	var profile: float
	if d < 6.0:
		profile = GORGE_FLOOR
	elif d < 14.0:
		profile = lerpf(GORGE_FLOOR, GORGE_RIM, smoothstep(6.0, 14.0, d))
	else:
		# Борта плавно возвращаются к обычному рельефу к 30 м от оси.
		profile = GORGE_RIM * (1.0 - smoothstep(20.0, 30.0, d))
	return profile * mask


## Маска зоны S5: 1 внутри, 0 на границах и за ними; плавный сход 12 м.
func gorge_mask(x: float, z: float) -> float:
	var fade: float = GORGE_BORDER_FADE
	var mx: float = clampf(minf((-CORE_HALF - x) / fade, (x + PERIMETER_INNER) / fade), 0.0, 1.0)
	var mz: float = clampf(minf((-CORE_HALF - z) / fade, (z + PERIMETER_INNER) / fade), 0.0, 1.0)
	return smoothstep(0.0, 1.0, mx) * smoothstep(0.0, 1.0, mz)


## Профиль плотности для точки мира: смесь профилей двух зон на переходе.
## Возвращает копию — вызывающий может мутировать её без последствий.
func profile_at(x: float, z: float) -> Dictionary:
	var s := sample(x, z)
	var base: Dictionary = _zone_profile(int(s["zone"]))
	if int(s["blend"]) < 0 or float(s["t"]) <= 0.0:
		return base.duplicate(true)
	var other: Dictionary = _zone_profile(int(s["blend"]))
	return _mix_profiles(base, other, float(s["t"]))


func zone_name(zone: int) -> String:
	if zone < 0 or zone >= ZONE_NAMES.size():
		return "unknown"
	return ZONE_NAMES[zone]


func zone_color(zone: int) -> Color:
	if zone < 0 or zone >= ZONE_COLORS.size():
		return Color.MAGENTA
	return ZONE_COLORS[zone]


# ------------------------------------------------------------------ внутреннее

## Расстояние до ближайшей линии сетки зон (±30) и до периметра (±75).
func _distance_to_border(x: float, z: float) -> float:
	var ax: float = absf(x)
	var az: float = absf(z)
	return minf(
		minf(absf(ax - CORE_HALF), absf(ax - PERIMETER_INNER)),
		minf(absf(az - CORE_HALF), absf(az - PERIMETER_INNER))
	)


## Соседняя зона за БЛИЖАЙШЕЙ линией сетки (а не через 1 м): иначе смешение
## профилей включалось бы только в метре от границы вместо полосы 8–12 м.
## Координаты уже искажённые — линии те же, что в geometric_zone().
func _neighbor_zone(x: float, z: float, zone: int) -> int:
	var best: float = INF
	var neighbor: int = -1
	for axis in [0, 1]:
		var value: float = x if axis == 0 else z
		for side in [-1.0, 1.0]:
			for line in [side * CORE_HALF, side * PERIMETER_INNER]:
				var dist: float = absf(value - line)
				if dist >= best:
					continue
				# Пробуем точку сразу ЗА линией в сторону стороны света.
				var probe: int
				if axis == 0:
					probe = geometric_zone(line + side * 0.5, z)
				else:
					probe = geometric_zone(x, line + side * 0.5)
				if probe != zone:
					best = dist
					neighbor = probe
	return neighbor


## Профиль зоны; переходные углы — среднее двух соседей (по плану S6–S8),
## пересчитываются один раз на setup и кэшируются.
func _zone_profile(zone: int) -> Dictionary:
	if _zone_profiles.has(zone):
		return _zone_profiles[zone]
	var profile: Dictionary
	if BASE_PROFILES.has(zone):
		profile = BASE_PROFILES[zone]
	else:
		match zone:
			Zone.CORNER_NE:
				profile = _corner_profile(BASE_PROFILES[Zone.FOREST], BASE_PROFILES[Zone.RUINS])
			Zone.CORNER_SE:
				profile = _corner_profile(BASE_PROFILES[Zone.RUINS], BASE_PROFILES[Zone.SWAMP])
			Zone.CORNER_SW:
				profile = _corner_profile(BASE_PROFILES[Zone.SWAMP], BASE_PROFILES[Zone.FIELDS])
			_:
				profile = BASE_PROFILES[Zone.PERIMETER]
	_zone_profiles[zone] = profile
	return profile


## Угол — смесь двух соседей БЕЗ источников света (план: S6–S8 без света
## и без ориентиров): сначала средние плотности, потом свет принудительно 0.
func _corner_profile(a: Dictionary, b: Dictionary) -> Dictionary:
	var profile: Dictionary = _mix_profiles(a, b, 0.5)
	profile["light_chance"] = 0.0
	return profile


func _mix_profiles(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var result := {}
	# Объединение ключей: у зон разные наборы объектов (колонны только в руинах,
	# камыш только в болоте), и в углах-переходах должны встречаться оба.
	var keys: Array = a.keys()
	for key in b.keys():
		if not keys.has(key):
			keys.append(key)
	for key in keys:
		var value_a: float = float(a.get(key, 0.0))
		var value_b: float = float(b.get(key, 0.0))
		if key == "light_chance":
			result[key] = lerpf(value_a, value_b, t)
		else:
			result[key] = int(round(lerpf(value_a, value_b, t)))
	return result
