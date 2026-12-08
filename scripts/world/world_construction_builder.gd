extends Node
class_name WorldBuilder
## «ВЕДМАК 90» — world_builder.gd: строит ночной low-poly ландшафт, деревню,
## окружение и связанную с построением графику (небо, освещение, коллизии GPU).
## Отвечает ТОЛЬКО за мир/окружение; игрока и врагов НЕ создаёт.

# Половина стороны карты (±90 м): экспансия до 180×180.
const WorldMaterials := preload("res://scripts/world/props/terrain_materials_overview.gd")
const WinterLight := preload("res://scripts/world/lighting_winter_setup.gd")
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

var _lamp_lights: Array[OmniLight3D] = []

# Кэш материалов: одинаковые параметры → один Resource (меньше памяти,
# меньше узлов ресурсов, шанс на авто-батчинг draw calls). Ключ обязан
# соответствовать параметрам: повторный вызов с тем же ключом возвращает
# уже созданный ресурс и НЕ перезаписывает его параметры.
var _materials := WorldMaterials.new()


func _init() -> void:
	_materials.enable_detail = ENABLE_MATERIAL_DETAIL

# Корень сцены (World3D) для Environment/освещения и контейнер $World для геометрии.
var _world_root: Node3D
var _world_node: Node3D

# ------------------------------------------------------------------ подсистемы
# Раскладка посёлка, шов моделей пропов и рельеф вынесены в отдельные модули
# (scripts/world/village_layout.gd, prop_model_spawner.gd, terrain_builder.gd).
# WorldBuilder остаётся фасадом и строит саму деревню: дома, фонари, утварь, землю.
var _layout_owner := VillageLayout.new()
var _prop_models := PropModelSpawner.new()
var _terrain := TerrainBuilder.new()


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
	return _layout_owner.get_seed()


# ------------------------------------------------------------------ процедурная раскладка

## Детерминированная раскладка посёлка (делегирует в VillageLayout).
func generate_layout(world_seed: int) -> void:
	_layout_owner.generate(world_seed)


## Точки спавна врагов из раскладки (делегирует в VillageLayout).
func get_enemy_spawn_points() -> Array[Vector3]:
	return _layout_owner.get_enemy_spawn_points()


## Фабрика материалов с кэшем: одинаковый (albedo, roughness, metallic, emission)
## должен жить под одним ключом. Повторное использование одного Resource для
## многих мешей дешевле, чем создание нового StandardMaterial3D на каждый объект.
## ShaderMaterial (трава/кроны) через этот метод НЕ проходит — у них свои параметры.
func _get_or_create_material(key: StringName, albedo: Color, roughness: float = 1.0,
		metallic: float = 0.0, emission: Color = Color.BLACK,
		emission_energy: float = 0.0) -> StandardMaterial3D:
	return _materials.get_or_create(key, albedo, roughness, metallic, emission, emission_energy)


# ------------------------------------------------------------------ графика

func setup_environment() -> void:
	WinterLight.build_environment(_world_root, ENABLE_EXPENSIVE_GI)


func setup_lights() -> void:
	WinterLight.build_lights(_world_root)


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
	var layout: Dictionary = _layout_owner.get_layout()
	if layout.is_empty():
		generate_layout(0)
		layout = _layout_owner.get_layout()
	# Всё размещение уже решено в раскладке — здесь только инстанциирование.
	for house: Dictionary in layout["houses"]:
		_build_house(house["pos"], house["yaw"])

	# --- Фонарные столбы вдоль обочин. Реальный OmniLight3D — только у трёх
	# столбов (фиксированный бюджет света), остальные — emissive-суррогат:
	# шар остаётся ярким и его подхватывает Glow, но свет в кластеризации
	# Forward+ не тратится.
	for lamp: Dictionary in layout["lamps"]:
		_build_lamp(lamp["pos"], lamp["light"])

	# --- Костры в бочках — тёплые пятна света среди холода. Реальный огонь
	# зажигаем у одного костра (бюджет света), у остальных — тлеющие угли.
	for fire: Dictionary in layout["fires"]:
		_build_fire_barrel(fire["pos"], fire["light"])

	# Деревья и забор собираются через MultiMesh в build_terrain().

	# --- Ящики у изб.
	for crate: Vector3 in layout["crates"]:
		_build_crate(crate)
	
	# --- Дополнительные детали: камни, брёвна, мусор
	_build_rock_cluster(layout["rock_cluster"])
	_build_log_pile(Vector3(-10, 0, 0))
	_build_debris(Vector3(4, 0, 7))

	# --- Утварь деревни: колодец-ориентир, указатели у дорог, бочки, стога и
	# телега. Позиции пришли из generate_layout(): без пересечений с избами,
	# дорогами и столбами. Крупные предметы получают коллизию, мелочь — нет.
	_build_well(layout["well"])
	for sign: Dictionary in layout["signposts"]:
		_build_signpost(sign["pos"], sign["yaw"])
	for cluster: Vector3 in layout["barrel_clusters"]:
		_build_barrel_cluster(cluster)
	for hay: Dictionary in layout["haystacks"]:
		_build_haystack(hay["pos"], hay["radius"], hay["height"])
	var cart: Dictionary = layout["cart"]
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

## Ставит готовую модель вместо процедурной геометрии (делегирует в PropModelSpawner).
## Возвращает false, если модели нет или её не удалось загрузить, — тогда
## вызывающий строит процедурный вариант.
func _spawn_prop_model(key: StringName, pos: Vector3, yaw: float, with_collider: bool = true) -> bool:
	return _prop_models.spawn(_world_node, key, pos, yaw, with_collider)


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

## Рельеф, растительность и коллизии GPU-частиц (делегирует в TerrainBuilder).
## Сид рельефа продолжает последовательность раскладки (next_seed), поэтому у
## каждого мира свои камни/трава — как было при прямом доступе к _rng.
func build_terrain() -> void:
	_terrain.build_terrain(_world_node, _layout_owner.get_layout(),
			_layout_owner.is_free, _layout_owner.next_seed())


## Подложка коллизий для GPU-частиц: кубические осколки отскакивают от пола
## силами видеокарты (ParticleProcessMaterial.COLLISION_RIGID) — Physics Overload
## от CPU-линков RigidBody3D полностью исключён (делегирует в TerrainBuilder).
func setup_gpu_particle_collisions() -> void:
	_terrain.setup_gpu_particle_collisions(_world_node)
