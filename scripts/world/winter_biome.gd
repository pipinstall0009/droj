extends Node3D
class_name WinterBiome

## Ссылка на класс рельефа через preload, а не через глобальный class_name:
## глобальный кэш классов обновляет только редактор, и headless-прогон
## (тесты, CI) не увидел бы новый тип.
const WinterTerrain := preload("res://scripts/world/winter_terrain.gd")

## ============================================================================
## WINTER BIOME — процедурная зимняя локация 500×500 м.
## Реализует спецификацию procedural_location.gd на корректном API Godot 4.7:
##   • сетка 10 м (2500 ячеек) для равномерной раскладки;
##   • 23 типа объектов, разбросанных по карте без кластеров;
##   • MultiMesh-батчинг повторяемых типов (деревья, камни, забор, следы);
##   • коллизии у «твёрдых» объектов, пол — один меш + одна коллизия;
##   • детерминированный сид: 0 — новый мир на каждый запуск.
## Внешних GLB в проекте нет, поэтому все 23 типа собраны из примитивов —
## так же, как модель ГГ и деревня (WorldBuilder).
## ============================================================================

const WORLD_SIZE: float = 500.0          # метров по каждой оси
const GRID_CELL_SIZE: float = 10.0       # шаг сетки раскладки
const SPAWN_CLEARING: float = 10.0       # свободная поляна вокруг спавна игрока
const PLACE_ATTEMPTS: int = 80
const BATCH_THRESHOLD: int = 4           # >= 4 копий → MultiMesh
const EDGE_INSET: float = 14.0           # не ставим объекты у самой кромки

## 23 типа объектов (как в спецификации). count — сколько экземпляров,
## min_dist — минимальная дистанция до других объектов, col_* — коллизия.
const PROP_DEFS: Array[Dictionary] = [
	{ "id": &"tree_small", "count": 24, "min_dist": 3.5, "col_shape": "cyl", "col_radius": 0.28, "col_height": 1.8, "scalable": true },
	{ "id": &"tree_large", "count": 16, "min_dist": 5.0, "col_shape": "cyl", "col_radius": 0.42, "col_height": 2.6, "scalable": true },
	{ "id": &"rock_small", "count": 22, "min_dist": 2.5, "col_shape": "cyl", "col_radius": 0.45, "col_height": 0.7, "scalable": true },
	{ "id": &"rock_large", "count": 8, "min_dist": 5.0, "col_shape": "cyl", "col_radius": 0.95, "col_height": 1.2, "scalable": true },
	{ "id": &"ice_crystal", "count": 10, "min_dist": 4.0, "col_shape": "cyl", "col_radius": 0.4, "col_height": 1.6, "scalable": true },
	{ "id": &"snow_fence", "count": 14, "min_dist": 3.0, "col_shape": "box", "col_size": Vector3(2.0, 1.0, 0.2) },
	{ "id": &"animal_track", "count": 9, "min_dist": 3.0, "col_shape": "none" },
	{ "id": &"berry_bush", "count": 8, "min_dist": 3.5, "col_shape": "cyl", "col_radius": 0.5, "col_height": 0.9, "scalable": true },
	{ "id": &"lantern", "count": 6, "min_dist": 6.0, "col_shape": "cyl", "col_radius": 0.12, "col_height": 2.2 },
	{ "id": &"deer", "count": 2, "min_dist": 12.0, "col_shape": "box", "col_size": Vector3(0.6, 1.3, 1.2) },
	{ "id": &"trap", "count": 2, "min_dist": 6.0, "col_shape": "box", "col_size": Vector3(0.9, 0.2, 0.9) },
	{ "id": &"tent", "count": 1, "min_dist": 14.0, "col_shape": "box", "col_size": Vector3(2.2, 1.6, 2.6) },
	{ "id": &"rug_floor", "count": 1, "min_dist": 6.0, "col_shape": "none" },
	{ "id": &"campfire", "count": 1, "min_dist": 14.0, "col_shape": "box", "col_size": Vector3(1.2, 0.4, 1.2) },
	{ "id": &"ice_well", "count": 1, "min_dist": 14.0, "col_shape": "box", "col_size": Vector3(1.8, 1.2, 1.8) },
	{ "id": &"stone_vein", "count": 3, "min_dist": 8.0, "col_shape": "box", "col_size": Vector3(1.3, 0.8, 1.3) },
	{ "id": &"tower_obs", "count": 1, "min_dist": 20.0, "col_shape": "box", "col_size": Vector3(1.9, 3.2, 1.9) },
	{ "id": &"weapon_cache", "count": 1, "min_dist": 10.0, "col_shape": "box", "col_size": Vector3(1.1, 0.7, 0.8) },
	{ "id": &"medical_supply", "count": 2, "min_dist": 8.0, "col_shape": "box", "col_size": Vector3(0.8, 0.6, 0.6) },
	{ "id": &"fuel_barrel", "count": 3, "min_dist": 6.0, "col_shape": "cyl", "col_radius": 0.4, "col_height": 0.9 },
	{ "id": &"foundations", "count": 1, "min_dist": 20.0, "col_shape": "box", "col_size": Vector3(4.4, 0.4, 3.6) },
	{ "id": &"snow_golem", "count": 1, "min_dist": 10.0, "col_shape": "cyl", "col_radius": 0.6, "col_height": 1.7 },
	{ "id": &"weather_station", "count": 1, "min_dist": 16.0, "col_shape": "cyl", "col_radius": 0.3, "col_height": 2.0 },
]

## Сид: 0 — новый мир на каждый запуск, иначе детерминированная раскладка.
@export var world_seed: int = 0

var _rng := RandomNumberGenerator.new()
var _free_cells: Array[Vector2i] = []
var _placed: Array[Dictionary] = []        # { pos, min_dist, scale }
var _type_counts: Dictionary = {}

var _mat_snow: StandardMaterial3D
var _mat_bark: StandardMaterial3D
var _mat_pine: StandardMaterial3D
var _mat_stone: StandardMaterial3D
var _mat_ice: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_canvas: StandardMaterial3D
var _mat_metal: StandardMaterial3D
var _mat_dark: StandardMaterial3D
var _mat_red: StandardMaterial3D
var _mat_yellow: StandardMaterial3D
var _mat_ember: StandardMaterial3D
var _mat_coal: StandardMaterial3D
var _mat_carrot: StandardMaterial3D
var _mat_bush: StandardMaterial3D
var _mat_deer: StandardMaterial3D
var _mat_track: StandardMaterial3D

var _seed: int = 0
var _terrain: WinterTerrain = null
var _player: AdvancedPlayerController = null
var _snow: GPUParticles3D = null


func _ready() -> void:
	_seed = _resolve_seed()
	if _seed == 0:
		_seed = randi()
	_rng.seed = _seed
	_init_materials()
	_init_grid()
	_build_environment()
	_build_terrain()
	_build_props()
	_spawn_player()
	_build_snowfall()
	_build_hint_ui()
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)


## Сид мира: --world-seed=N в аргументах после "--", иначе @export world_seed.
func _resolve_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world-seed="):
			return maxi(int(arg.trim_prefix("--world-seed=")), 0)
	return world_seed


# ------------------------------------------------------------------ окружение и пол

func _build_environment() -> void:
	var env_node := WorldEnvironment.new()
	env_node.name = "WinterEnvironment"
	var env := Environment.new()

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.28, 0.42)
	sky_mat.sky_horizon_color = Color(0.62, 0.68, 0.8)
	sky_mat.sky_curve = 0.12
	sky_mat.sky_energy_multiplier = 0.85
	sky_mat.ground_bottom_color = Color(0.72, 0.78, 0.88)
	sky_mat.ground_horizon_color = Color(0.6, 0.66, 0.78)
	sky_mat.sun_angle_max = 10.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.background_sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	# Морозная дымка: дешёвый экспоненциальный туман, без объёмного.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0032
	env.fog_light_color = Color(0.72, 0.78, 0.9)
	env.fog_sky_affect = 0.0
	# Дешёвая глубина на стыках и мягкий морозный bloom — без SDFGI/SSR
	# (в деревне они замерены как просадка до 12 FPS на RTX 3070).
	env.sdfgi_enabled = false
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 0.9
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env_node.environment = env
	add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.name = "WinterSun"
	sun.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
	sun.light_color = Color(0.86, 0.9, 1.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)


func _build_terrain() -> void:
	_terrain = WinterTerrain.new()
	_terrain.name = "Terrain"
	add_child(_terrain)
	_terrain.generate(_seed)
	_build_bounds()


## Высота рельефа (делегат для раскладки и тестов).
func height_at(wx: float, wz: float) -> float:
	return _terrain.height_at(wx, wz) if _terrain != null else 0.0


## Невидимые стены по периметру: за кромку мира не убежать.
func _build_bounds() -> void:
	var half: float = WORLD_SIZE * 0.5
	for axis in 2:
		for sign_side in [-1.0, 1.0]:
			var wall := StaticBody3D.new()
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(2.0, 4.0, WORLD_SIZE) if axis == 0 else Vector3(WORLD_SIZE, 4.0, 2.0)
			col.shape = box
			col.position = Vector3(sign_side * (half - 1.0), 2.0, 0.0) if axis == 0 \
				else Vector3(0.0, 2.0, sign_side * (half - 1.0))
			wall.add_child(col)
			add_child(wall)


# ------------------------------------------------------------------ раскладка объектов

## Сетка 10 м: 50 × 50 = 2500 ячеек; каждая ячейка держит максимум один объект.
func _init_grid() -> void:
	var cells: int = int(WORLD_SIZE / GRID_CELL_SIZE)
	for gx in cells:
		for gz in cells:
			_free_cells.append(Vector2i(gx, gz))
	_free_cells.shuffle()


func _cell_position(cell: Vector2i) -> Vector3:
	var half: float = WORLD_SIZE * 0.5
	var jitter: float = GRID_CELL_SIZE * 0.35
	var pos := Vector3(
		(cell.x + 0.5) * GRID_CELL_SIZE - half + _rng.randf_range(-jitter, jitter),
		0.0,
		(cell.y + 0.5) * GRID_CELL_SIZE - half + _rng.randf_range(-jitter, jitter)
	)
	# Объекты ставятся на поверхность рельефа, а не в плоскость y=0.
	pos.y = height_at(pos.x, pos.z)
	return pos


## Свободна ли точка: поляна спавна, кромка карты и дистанции до соседей.
func _is_free(pos: Vector3, min_dist: float) -> bool:
	var flat := Vector2(pos.x, pos.z)
	var limit: float = WORLD_SIZE * 0.5 - EDGE_INSET
	if absf(flat.x) > limit or absf(flat.y) > limit:
		return false
	if flat.length() < SPAWN_CLEARING + min_dist:
		return false
	for entry: Dictionary in _placed:
		var other: Vector3 = entry["pos"]
		var required: float = maxf(min_dist, float(entry["min_dist"]))
		if flat.distance_to(Vector2(other.x, other.z)) < required:
			return false
	return true


## Один объект: свободная ячейка из перетасованного пула → позиция → проверка.
## Возвращает {xform, scale} или null, если места не нашлось.
func _find_place(def: Dictionary) -> Variant:
	for attempt in PLACE_ATTEMPTS:
		if _free_cells.is_empty():
			return null
		var cell: Vector2i = _free_cells.pop_back()
		var pos: Vector3 = _cell_position(cell)
		var min_dist: float = def["min_dist"]
		if not _is_free(pos, min_dist):
			continue
		var scale: float = _rng.randf_range(0.85, 1.25) if def.has("scalable") else 1.0
		var yaw: float = _rng.randf() * TAU
		_placed.append({ "pos": pos, "min_dist": min_dist, "scale": scale })
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale))
		return { "xform": Transform3D(basis, pos), "scale": scale, "yaw": yaw }
	return null


func _build_props() -> void:
	for def: Dictionary in PROP_DEFS:
		var id: StringName = def["id"]
		var places: Array = []
		for i in int(def["count"]):
			var place: Variant = _find_place(def)
			if place != null:
				places.append(place)
		if places.is_empty():
			continue
		var parts: Array = _build_parts(id)
		if places.size() >= BATCH_THRESHOLD:
			_batch_type(id, parts, places)
		else:
			for place: Dictionary in places:
				_instantiate_prop(id, parts, place)
		_add_collisions(def, places)
		_type_counts[id] = places.size()


## Публичный снимок раскладки для тестов (копия).
func get_type_counts() -> Dictionary:
	return _type_counts.duplicate()


func get_placed_positions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _placed:
		result.append(entry.duplicate())
	return result


# ------------------------------------------------------------------ инстанциирование

## Повторяемый тип: по одному MultiMeshInstance3D на часть модели.
## Трансформ инстанса = размещение × локальный трансформ части.
func _batch_type(id: StringName, parts: Array, places: Array) -> void:
	for part: Dictionary in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part["mesh"]
		mm.instance_count = places.size()
		for i in places.size():
			mm.set_instance_transform(i, (places[i]["xform"] as Transform3D) * (part["local"] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_%s_%s" % [id, part["name"]]
		mmi.multimesh = mm
		mmi.material_override = part["material"]
		add_child(mmi)


## Уникальный объект: отдельный узел из частей модели.
func _instantiate_prop(id: StringName, parts: Array, place: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Prop_%s" % id
	root.transform = place["xform"]
	for part: Dictionary in parts:
		var inst := MeshInstance3D.new()
		inst.name = part["name"]
		inst.mesh = part["mesh"]
		inst.material_override = part["material"]
		inst.transform = part["local"]
		root.add_child(inst)
	add_child(root)


## Коллизии по типу объекта: цилиндр/бокс (кроме чисто декоративных).
func _add_collisions(def: Dictionary, places: Array) -> void:
	var shape_kind: String = def.get("col_shape", "none")
	if shape_kind == "none":
		return
	for place: Dictionary in places:
		var scale: float = place["scale"]
		var body := StaticBody3D.new()
		body.rotation.y = place["yaw"]
		var col := CollisionShape3D.new()
		if shape_kind == "cyl":
			var cyl := CylinderShape3D.new()
			cyl.radius = float(def["col_radius"]) * scale
			cyl.height = float(def["col_height"]) * scale
			col.shape = cyl
			col.position.y = cyl.height * 0.5
		else:
			var box := BoxShape3D.new()
			box.size = (def["col_size"] as Vector3) * scale
			col.shape = box
			col.position.y = box.size.y * 0.5
		body.add_child(col)
		body.position = place["xform"].origin
		add_child(body)


# ------------------------------------------------------------------ материалы

func _init_materials() -> void:
	_mat_snow = _mat(Color(0.93, 0.96, 1.0), 0.8)
	_mat_bark = _mat(Color(0.27, 0.21, 0.15), 0.9)
	_mat_pine = _mat(Color(0.13, 0.23, 0.18), 0.9)
	_mat_stone = _mat(Color(0.42, 0.45, 0.49), 0.95)
	_mat_ice = _mat(Color(0.72, 0.88, 1.0), 0.15, 0.1, Color(0.3, 0.62, 0.9), 1.3)
	_mat_wood = _mat(Color(0.36, 0.26, 0.16), 0.9)
	_mat_canvas = _mat(Color(0.44, 0.42, 0.36), 0.95)
	_mat_metal = _mat(Color(0.56, 0.6, 0.64), 0.35, 0.8)
	_mat_dark = _mat(Color(0.15, 0.16, 0.18), 0.6)
	_mat_red = _mat(Color(0.78, 0.13, 0.11), 0.55)
	_mat_yellow = _mat(Color(0.86, 0.7, 0.2), 0.5)
	_mat_ember = _mat(Color(1.0, 0.5, 0.15), 0.4, 0.0, Color(1.0, 0.45, 0.12), 3.0)
	_mat_coal = _mat(Color(0.07, 0.07, 0.08), 0.7)
	_mat_carrot = _mat(Color(0.92, 0.48, 0.12), 0.7)
	_mat_bush = _mat(Color(0.2, 0.3, 0.18), 0.9)
	_mat_deer = _mat(Color(0.45, 0.33, 0.22), 0.9)
	_mat_track = _mat(Color(0.55, 0.62, 0.72), 0.95)


func _mat(color: Color, roughness: float, metallic: float = 0.0,
		emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


# ------------------------------------------------------------------ части моделей

func _box_part(part_name: String, size: Vector3, at: Vector3, mat: Material,
		rot: Vector3 = Vector3.ZERO) -> Dictionary:
	var mesh := BoxMesh.new()
	mesh.size = size
	return { "name": part_name, "mesh": mesh, "local": Transform3D(Basis.from_euler(rot), at), "material": mat }


func _cyl_part(part_name: String, top_r: float, bottom_r: float, height: float,
		at: Vector3, mat: Material, segments: int = 8,
		rot: Vector3 = Vector3.ZERO) -> Dictionary:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	return { "name": part_name, "mesh": mesh, "local": Transform3D(Basis.from_euler(rot), at), "material": mat }


func _sphere_part(part_name: String, radius: float, at: Vector3, mat: Material,
		scale: Vector3 = Vector3.ONE) -> Dictionary:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	return {
		"name": part_name,
		"mesh": mesh,
		"local": Transform3D(Basis.IDENTITY.scaled(scale), at),
		"material": mat,
	}


func _prism_part(part_name: String, size: Vector3, at: Vector3, mat: Material) -> Dictionary:
	var mesh := PrismMesh.new()
	mesh.size = size
	return { "name": part_name, "mesh": mesh, "local": Transform3D(Basis.IDENTITY, at), "material": mat }


## Все 23 типа объектов. Каждый — набор частей из примитивов.
func _build_parts(id: StringName) -> Array:
	match id:
		&"tree_small":
			return [
				_cyl_part("trunk", 0.09, 0.16, 1.6, Vector3(0, 0.8, 0), _mat_bark),
				_cyl_part("crown_a", 0.0, 0.95, 1.7, Vector3(0, 2.1, 0), _mat_pine),
				_cyl_part("snow_cap", 0.0, 0.55, 1.0, Vector3(0, 2.95, 0), _mat_snow),
			]
		&"tree_large":
			return [
				_cyl_part("trunk", 0.14, 0.24, 2.4, Vector3(0, 1.2, 0), _mat_bark),
				_cyl_part("crown_a", 0.0, 1.5, 2.2, Vector3(0, 3.0, 0), _mat_pine),
				_cyl_part("crown_b", 0.0, 1.1, 1.8, Vector3(0, 4.2, 0), _mat_pine),
				_cyl_part("crown_c", 0.0, 0.7, 1.4, Vector3(0, 5.3, 0), _mat_pine),
				_cyl_part("snow_cap", 0.0, 0.42, 0.8, Vector3(0, 6.1, 0), _mat_snow),
			]
		&"rock_small":
			return [
				_sphere_part("rock", 0.5, Vector3(0, 0.3, 0), _mat_stone, Vector3(1.0, 0.7, 1.0)),
				_sphere_part("snow", 0.34, Vector3(0.02, 0.53, 0.02), _mat_snow, Vector3(1.0, 0.35, 1.0)),
			]
		&"rock_large":
			return [
				_sphere_part("rock_a", 0.95, Vector3(0, 0.55, 0), _mat_stone, Vector3(1.0, 0.8, 1.0)),
				_sphere_part("rock_b", 0.6, Vector3(0.75, 0.42, 0.3), _mat_stone, Vector3(1.0, 0.75, 1.0)),
				_sphere_part("snow", 0.7, Vector3(-0.1, 0.95, 0), _mat_snow, Vector3(1.0, 0.3, 0.9)),
			]
		&"ice_crystal":
			return [
				_cyl_part("base", 0.6, 0.7, 0.3, Vector3(0, 0.15, 0), _mat_stone, 8),
				_box_part("spike_a", Vector3(0.22, 1.5, 0.22), Vector3(0, 0.9, 0), _mat_ice, Vector3(0.0, 0.2, 0.18)),
				_box_part("spike_b", Vector3(0.18, 1.1, 0.18), Vector3(0.35, 0.7, 0.1), _mat_ice, Vector3(0.1, 0.0, -0.3)),
				_box_part("spike_c", Vector3(0.16, 0.9, 0.16), Vector3(-0.3, 0.6, -0.15), _mat_ice, Vector3(-0.15, 0.0, 0.25)),
			]
		&"snow_fence":
			return [
				_box_part("post_a", Vector3(0.12, 1.0, 0.12), Vector3(-0.9, 0.5, 0), _mat_wood),
				_box_part("post_b", Vector3(0.12, 1.0, 0.12), Vector3(0.9, 0.5, 0), _mat_wood),
				_box_part("rail_a", Vector3(2.0, 0.08, 0.07), Vector3(0, 0.45, 0), _mat_wood),
				_box_part("rail_b", Vector3(2.0, 0.08, 0.07), Vector3(0, 0.82, 0), _mat_wood),
				_box_part("snow", Vector3(2.0, 0.05, 0.09), Vector3(0, 0.9, 0), _mat_snow),
			]
		&"animal_track":
			return [
				_sphere_part("print_a", 0.09, Vector3(-0.12, 0.02, -0.32), _mat_track, Vector3(1.0, 0.12, 1.5)),
				_sphere_part("print_b", 0.09, Vector3(0.14, 0.02, -0.08), _mat_track, Vector3(1.0, 0.12, 1.5)),
				_sphere_part("print_c", 0.09, Vector3(-0.1, 0.02, 0.16), _mat_track, Vector3(1.0, 0.12, 1.5)),
				_sphere_part("print_d", 0.09, Vector3(0.12, 0.02, 0.4), _mat_track, Vector3(1.0, 0.12, 1.5)),
			]
		&"berry_bush":
			var parts: Array = [
				_sphere_part("bush", 0.55, Vector3(0, 0.42, 0), _mat_bush, Vector3(1.0, 0.8, 1.0)),
			]
			for i in 6:
				var angle := TAU * float(i) / 6.0
				parts.append(_sphere_part("berry_%d" % i, 0.06,
					Vector3(cos(angle) * 0.42, 0.55 + sin(angle * 2.0) * 0.12, sin(angle) * 0.42), _mat_red))
			return parts
		&"lantern":
			return [
				_box_part("base", Vector3(0.3, 0.12, 0.3), Vector3(0, 0.06, 0), _mat_stone),
				_cyl_part("post", 0.06, 0.09, 2.2, Vector3(0, 1.15, 0), _mat_wood),
				_box_part("head", Vector3(0.26, 0.32, 0.26), Vector3(0, 2.4, 0), _mat_ember),
				_prism_part("cap", Vector3(0.36, 0.2, 0.36), Vector3(0, 2.66, 0), _mat_dark),
			]
		&"deer":
			return [
				_box_part("body", Vector3(0.5, 0.42, 1.05), Vector3(0, 0.95, 0), _mat_deer),
				_box_part("neck", Vector3(0.18, 0.45, 0.24), Vector3(0, 1.3, -0.42), _mat_deer, Vector3(0.35, 0, 0)),
				_box_part("head", Vector3(0.2, 0.2, 0.38), Vector3(0, 1.53, -0.6), _mat_deer),
				_box_part("ear_l", Vector3(0.06, 0.14, 0.04), Vector3(-0.1, 1.66, -0.55), _mat_deer, Vector3(0, 0, 0.3)),
				_box_part("ear_r", Vector3(0.06, 0.14, 0.04), Vector3(0.1, 1.66, -0.55), _mat_deer, Vector3(0, 0, -0.3)),
				_box_part("antler_l", Vector3(0.04, 0.32, 0.04), Vector3(-0.09, 1.78, -0.58), _mat_bark, Vector3(0, 0, 0.35)),
				_box_part("antler_r", Vector3(0.04, 0.32, 0.04), Vector3(0.09, 1.78, -0.58), _mat_bark, Vector3(0, 0, -0.35)),
				_box_part("leg_fl", Vector3(0.09, 0.72, 0.09), Vector3(-0.18, 0.36, -0.38), _mat_deer),
				_box_part("leg_fr", Vector3(0.09, 0.72, 0.09), Vector3(0.18, 0.36, -0.38), _mat_deer),
				_box_part("leg_bl", Vector3(0.09, 0.72, 0.09), Vector3(-0.18, 0.36, 0.38), _mat_deer),
				_box_part("leg_br", Vector3(0.09, 0.72, 0.09), Vector3(0.18, 0.36, 0.38), _mat_deer),
			]
		&"trap":
			return [
				_cyl_part("base", 0.42, 0.45, 0.1, Vector3(0, 0.05, 0), _mat_dark, 10),
				_box_part("jaw_a", Vector3(0.72, 0.07, 0.12), Vector3(0, 0.13, -0.26), _mat_metal, Vector3(0.35, 0, 0)),
				_box_part("jaw_b", Vector3(0.72, 0.07, 0.12), Vector3(0, 0.13, 0.26), _mat_metal, Vector3(-0.35, 0, 0)),
				_box_part("tooth_l", Vector3(0.06, 0.16, 0.06), Vector3(-0.28, 0.2, -0.2), _mat_metal),
				_box_part("tooth_r", Vector3(0.06, 0.16, 0.06), Vector3(0.28, 0.2, -0.2), _mat_metal),
				_sphere_part("trigger", 0.08, Vector3(0, 0.16, 0.02), _mat_red),
			]
		&"tent":
			return [
				_box_part("base", Vector3(2.2, 1.1, 2.4), Vector3(0, 0.55, 0), _mat_canvas),
				_prism_part("roof", Vector3(2.6, 0.9, 2.6), Vector3(0, 1.55, 0), _mat_canvas),
				_box_part("door", Vector3(0.8, 0.9, 0.06), Vector3(0, 0.5, -1.22), _mat_dark),
				_box_part("snow", Vector3(2.6, 0.06, 2.6), Vector3(0, 1.98, 0), _mat_snow),
			]
		&"rug_floor":
			return [
				_box_part("rug", Vector3(1.4, 0.04, 2.0), Vector3(0, 0.02, 0), _mat_red),
				_box_part("rug_edge", Vector3(1.5, 0.03, 2.1), Vector3(0, 0.012, 0), _mat_wood),
			]
		&"campfire":
			var parts: Array = []
			for i in 6:
				var angle := TAU * float(i) / 6.0
				parts.append(_sphere_part("stone_%d" % i, 0.16,
					Vector3(cos(angle) * 0.52, 0.12, sin(angle) * 0.52), _mat_stone))
			parts.append(_cyl_part("log_a", 0.07, 0.07, 0.9, Vector3(0, 0.14, 0), _mat_bark, 6, Vector3(0, 0, PI * 0.5)))
			parts.append(_cyl_part("log_b", 0.07, 0.07, 0.9, Vector3(0, 0.18, 0), _mat_bark, 6, Vector3(PI * 0.5, 0, 0)))
			parts.append(_sphere_part("ember", 0.15, Vector3(0, 0.16, 0), _mat_ember, Vector3(1.0, 0.6, 1.0)))
			return parts
		&"ice_well":
			var parts: Array = []
			for i in 8:
				var angle := TAU * float(i) / 8.0
				parts.append(_box_part("ice_%d" % i, Vector3(0.42, 0.5, 0.22),
					Vector3(cos(angle) * 0.75, 0.25, sin(angle) * 0.75), _mat_ice, Vector3(0, -angle, 0)))
			parts.append(_box_part("post_l", Vector3(0.1, 1.4, 0.1), Vector3(-0.65, 0.7, 0), _mat_wood))
			parts.append(_box_part("post_r", Vector3(0.1, 1.4, 0.1), Vector3(0.65, 0.7, 0), _mat_wood))
			parts.append(_prism_part("roof", Vector3(1.6, 0.4, 0.9), Vector3(0, 1.55, 0), _mat_wood))
			return parts
		&"stone_vein":
			return [
				_box_part("vein_a", Vector3(0.7, 0.5, 0.7), Vector3(0, 0.25, 0), _mat_stone, Vector3(0.2, 0.3, 0.1)),
				_box_part("vein_b", Vector3(0.5, 0.4, 0.5), Vector3(0.55, 0.2, 0.2), _mat_stone, Vector3(-0.15, 0.6, 0.25)),
				_box_part("vein_c", Vector3(0.35, 0.3, 0.35), Vector3(-0.4, 0.15, -0.3), _mat_stone, Vector3(0.1, -0.4, -0.2)),
				_box_part("ice_a", Vector3(0.16, 0.3, 0.16), Vector3(0.1, 0.45, -0.1), _mat_ice, Vector3(0.2, 0.3, 0.4)),
				_box_part("ice_b", Vector3(0.12, 0.22, 0.12), Vector3(-0.25, 0.4, 0.2), _mat_ice, Vector3(-0.3, 0.2, 0.1)),
			]
		&"tower_obs":
			var parts: Array = []
			for sx in [-0.65, 0.65]:
				for sz in [-0.65, 0.65]:
					parts.append(_box_part("leg_%d_%d" % [int(sx * 100), int(sz * 100)],
						Vector3(0.14, 3.0, 0.14), Vector3(sx, 1.5, sz), _mat_wood))
			parts.append(_box_part("platform", Vector3(1.8, 0.14, 1.8), Vector3(0, 3.05, 0), _mat_wood))
			parts.append(_box_part("rail_a", Vector3(1.8, 0.08, 0.08), Vector3(0, 3.35, -0.86), _mat_wood))
			parts.append(_box_part("rail_b", Vector3(1.8, 0.08, 0.08), Vector3(0, 3.35, 0.86), _mat_wood))
			parts.append(_box_part("rail_c", Vector3(0.08, 0.08, 1.8), Vector3(-0.86, 3.35, 0), _mat_wood))
			parts.append(_box_part("rail_d", Vector3(0.08, 0.08, 1.8), Vector3(0.86, 3.35, 0), _mat_wood))
			parts.append(_prism_part("roof", Vector3(2.0, 0.5, 2.0), Vector3(0, 4.0, 0), _mat_dark))
			parts.append(_box_part("ladder_l", Vector3(0.05, 2.8, 0.05), Vector3(-0.2, 1.4, -0.95), _mat_wood))
			parts.append(_box_part("ladder_r", Vector3(0.05, 2.8, 0.05), Vector3(0.2, 1.4, -0.95), _mat_wood))
			return parts
		&"weapon_cache":
			return [
				_box_part("chest", Vector3(1.0, 0.5, 0.6), Vector3(0, 0.25, 0), _mat_wood),
				_box_part("lid", Vector3(1.02, 0.12, 0.62), Vector3(0, 0.56, 0), _mat_wood),
				_box_part("band_l", Vector3(0.06, 0.54, 0.64), Vector3(-0.3, 0.27, 0), _mat_metal),
				_box_part("band_r", Vector3(0.06, 0.54, 0.64), Vector3(0.3, 0.27, 0), _mat_metal),
				_box_part("lock", Vector3(0.12, 0.14, 0.06), Vector3(0, 0.32, -0.32), _mat_metal),
			]
		&"medical_supply":
			return [
				_box_part("crate", Vector3(0.7, 0.45, 0.5), Vector3(0, 0.22, 0), _mat_snow),
				_box_part("lid_edge", Vector3(0.72, 0.06, 0.52), Vector3(0, 0.46, 0), _mat_stone),
				_box_part("cross_v", Vector3(0.08, 0.26, 0.02), Vector3(0, 0.25, -0.26), _mat_red),
				_box_part("cross_h", Vector3(0.24, 0.08, 0.02), Vector3(0, 0.25, -0.26), _mat_red),
			]
		&"fuel_barrel":
			return [
				_cyl_part("barrel", 0.34, 0.34, 0.9, Vector3(0, 0.45, 0), _mat_yellow, 10),
				_cyl_part("hoop_a", 0.36, 0.36, 0.05, Vector3(0, 0.3, 0), _mat_dark, 10),
				_cyl_part("hoop_b", 0.36, 0.36, 0.05, Vector3(0, 0.6, 0), _mat_dark, 10),
				_cyl_part("cap", 0.1, 0.1, 0.06, Vector3(0.12, 0.92, 0), _mat_dark, 8),
			]
		&"foundations":
			return [
				_box_part("base", Vector3(4.4, 0.3, 3.6), Vector3(0, 0.15, 0), _mat_stone),
				_box_part("post_a", Vector3(0.16, 1.4, 0.16), Vector3(-2.0, 0.85, -1.6), _mat_wood),
				_box_part("post_b", Vector3(0.16, 1.4, 0.16), Vector3(2.0, 0.85, -1.6), _mat_wood),
				_box_part("post_c", Vector3(0.16, 1.4, 0.16), Vector3(-2.0, 0.85, 1.6), _mat_wood),
				_box_part("post_d", Vector3(0.16, 1.4, 0.16), Vector3(2.0, 0.85, 1.6), _mat_wood),
				_box_part("beam_a", Vector3(4.4, 0.12, 0.12), Vector3(0, 1.45, -1.6), _mat_wood),
				_box_part("beam_b", Vector3(4.4, 0.12, 0.12), Vector3(0, 1.45, 1.6), _mat_wood),
			]
		&"snow_golem":
			return [
				_sphere_part("bottom", 0.55, Vector3(0, 0.5, 0), _mat_snow),
				_sphere_part("middle", 0.4, Vector3(0, 1.2, 0), _mat_snow),
				_sphere_part("head", 0.3, Vector3(0, 1.72, 0), _mat_snow),
				_sphere_part("eye_l", 0.045, Vector3(-0.1, 1.8, -0.26), _mat_coal),
				_sphere_part("eye_r", 0.045, Vector3(0.1, 1.8, -0.26), _mat_coal),
				_cyl_part("nose", 0.0, 0.05, 0.24, Vector3(0, 1.74, -0.4), _mat_carrot, 6, Vector3(-PI * 0.5, 0, 0)),
				_box_part("arm_l", Vector3(0.5, 0.06, 0.06), Vector3(-0.55, 1.25, 0), _mat_bark, Vector3(0, 0, 0.5)),
				_box_part("arm_r", Vector3(0.5, 0.06, 0.06), Vector3(0.55, 1.25, 0), _mat_bark, Vector3(0, 0, -0.5)),
				_sphere_part("button_a", 0.04, Vector3(0, 1.28, -0.38), _mat_coal),
				_sphere_part("button_b", 0.04, Vector3(0, 1.08, -0.42), _mat_coal),
			]
		&"weather_station":
			var parts: Array = [
				_cyl_part("mast", 0.05, 0.07, 2.8, Vector3(0, 1.4, 0), _mat_metal, 8),
				_box_part("unit", Vector3(0.45, 0.45, 0.3), Vector3(0, 2.1, 0), _mat_dark),
				_box_part("panel", Vector3(0.6, 0.03, 0.42), Vector3(0, 2.5, 0), _mat_ice, Vector3(0, 0, 0.25)),
				_sphere_part("hub", 0.06, Vector3(0, 3.0, 0), _mat_metal),
			]
			for i in 3:
				var angle := TAU * float(i) / 3.0
				parts.append(_box_part("arm_%d" % i, Vector3(0.3, 0.03, 0.03),
					Vector3(cos(angle) * 0.15, 3.0, sin(angle) * 0.15), _mat_metal, Vector3(0, -angle, 0)))
				parts.append(_sphere_part("cup_%d" % i, 0.07,
					Vector3(cos(angle) * 0.3, 3.0, sin(angle) * 0.3), _mat_metal, Vector3(1.0, 0.7, 1.0)))
			return parts
	return []


# ------------------------------------------------------------------ игрок и UI

func _spawn_player() -> void:
	_player = AdvancedPlayerController.new()
	_player.name = "Player"
	_player.position = Vector3(0.0, height_at(0.0, 0.0) + 0.6, 0.0)
	add_child(_player)
	# Один фонарь у поляны спавна даёт тёплую точку притяжения.
	_add_lantern_light(Vector3(6.0, 0.0, -5.0))
	# Костёр в центре поляны — второй (и последний) источник света.
	_add_campfire_light(Vector3(-6.0, 0.0, 5.0))


func _add_lantern_light(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.45)
	light.light_energy = 2.2
	light.omni_range = 10.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 24.0
	light.distance_fade_length = 8.0
	light.position = Vector3(pos.x, height_at(pos.x, pos.z) + 2.4, pos.z)
	add_child(light)


func _add_campfire_light(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 3.0
	light.omni_range = 9.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 22.0
	light.distance_fade_length = 8.0
	light.position = Vector3(pos.x, height_at(pos.x, pos.z) + 0.6, pos.z)
	add_child(light)


## Снегопад: один GPU-эмиттер, который следует за игроком. Мир большой —
## гонять частицы по всей карте бессмысленно и дорого.
func _build_snowfall() -> void:
	_snow = GPUParticles3D.new()
	_snow.name = "Snowfall"
	_snow.amount = 320
	_snow.lifetime = 7.0
	_snow.preprocess = 3.0
	_snow.visibility_aabb = AABB(Vector3(-45.0, -20.0, -45.0), Vector3(90.0, 40.0, 90.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(32.0, 10.0, 32.0)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 10.0
	pm.gravity = Vector3(0.0, -2.2, 0.0)
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.4
	pm.scale_min = 0.4
	pm.scale_max = 0.9
	pm.color = Color(1.0, 1.0, 1.0, 0.9)
	_snow.process_material = pm

	var flake := QuadMesh.new()
	flake.size = Vector2(0.075, 0.075)
	var flake_mat := StandardMaterial3D.new()
	flake_mat.albedo_color = Color(0.95, 0.97, 1.0)
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flake_mat.vertex_color_use_as_albedo = true
	flake.material = flake_mat
	_snow.draw_pass_1 = flake
	_snow.local_coords = false
	add_child(_snow)
	if is_instance_valid(_player):
		_snow.global_position = _player.global_position + Vector3(0.0, 14.0, 0.0)


func _process(_delta: float) -> void:
	if _snow != null and is_instance_valid(_player):
		_snow.global_position = _player.global_position + Vector3(0.0, 14.0, 0.0)


func _build_hint_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	var label := Label.new()
	label.text = "ЗИМНИЙ БИОМ 500×500 · WASD — идти · Мышь — обзор · Esc — курсор · Ctrl+R — заново"
	label.position = Vector2(24.0, 18.0)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	add_child(layer)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(
			Input.MOUSE_MODE_VISIBLE if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
			else Input.MOUSE_MODE_CAPTURED
		)
