class_name VillageLayout
extends RefCounted
## Процедурная раскладка посёлка (вынесено из WorldBuilder).
## Детерминированно по сиду раскладывает дома, фонари, костры, утварь, деревья,
## холмы и точки спавна врагов. Сама по себе ничего не строит: возвращает план,
## который инстанциируют билдеры. Один и тот же сид — один и тот же мир;
## сид 0 — новый мир на каждый запуск.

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


## Детерминированная раскладка посёлка. world_seed = 0 — случайный мир.
func generate(world_seed: int) -> void:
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


## Готовый план раскладки (живой словарь — вызывающий не мутирует структуру).
func get_layout() -> Dictionary:
	return _layout


## Сид, по которому реально собрана раскладка (при world_seed=0 сюда
## попадает случайное значение, зафиксированное на этот запуск).
func get_seed() -> int:
	return int(_rng.seed)


## Следующее число из rng раскладки — продолжает детерминированную
## последовательность (рельеф сеет свой rng этим значением, как раньше).
func next_seed() -> int:
	return _rng.randi()


## Точки спавна врагов из раскладки (копия — вызывающий не мутирует план).
func get_enemy_spawn_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for point: Vector3 in _layout["enemy_spawns"]:
		result.append(point)
	return result


## Свободно ли место: не на поляне спавна, не на дорогах, не пересекается с
## уже стоящими объектами. ignore_road — для фонарей/указателей, которым
## положено стоять у самой обочины. Публичный: билдер рельефа использует его,
## чтобы не ставить камни на постройки.
func is_free(pos: Vector3, radius: float, margin: float = 0.6, ignore_road: bool = false) -> bool:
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
		if is_free(pos, radius, margin, ignore_road):
			_occupied.append({ "pos": pos, "radius": radius })
			return pos
	# Fallback: обход кольца min_radius без запаса, затем — фиксированная точка.
	for i in 16:
		var angle2: float = TAU * float(i) / 16.0
		var pos2 := Vector3(cos(angle2) * min_radius, 0.0, sin(angle2) * min_radius)
		if is_free(pos2, radius, 0.0, ignore_road):
			_occupied.append({ "pos": pos2, "radius": radius })
			return pos2
	_occupied.append({ "pos": Vector3(min_radius, 0.0, 0.0), "radius": radius })
	return Vector3(min_radius, 0.0, 0.0)


## Точка у обочины: пробуем ровно там, где задумано, иначе — свободное место.
func _find_roadside(along: float, side_offset: float, on_z_road: bool,
		radius: float, margin: float) -> Vector3:
	var pos: Vector3 = Vector3(along, 0.0, side_offset) if on_z_road else Vector3(side_offset, 0.0, along)
	if is_free(pos, radius, margin, true):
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
			if is_free(pos, 0.5, 0.8) and _far_from_other_spawns(spawns, pos):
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
