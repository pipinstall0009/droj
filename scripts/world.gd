extends Node3D
## «ВЕДМАК 90» — world.gd: собирает сцену, настраивает коммерческую ночную
## графику (ProceduralSky, SDFGI, Volumetric Fog, ACES, Glow), строит живой
## low-poly ландшафт с рельефом и ветром, спавнит игрока и роботов-врагов,
## связывает сигналы боя с интерфейсом через GameManager.

const TOTAL_ENEMIES := 8

@onready var world_node: Node3D = $World
@onready var actors_node: Node3D = $Actors
@onready var ui: UIDirector = $UI

var player: AdvancedPlayerController
var enemies: Array[Enemy] = []
var game_over_flag := false
var target_manager: TargetManager
var _toast_flags := { "dash": false }

# Автономная камера (AdvancedCamera3D): уровень держит прямую ссылку для
# Camera Juicing через публичный API apply_impulse_shake().
var camera_ref: AdvancedCamera3D

# Новые 3D-системы.
var audio_manager
var animation_controller
var loot_manager
var minimap
var post_fx

var _lamp_lights: Array[OmniLight3D] = []
var _lamp_timer := 0.0

# Буферы для MultiMesh (одна геометрия → 1 draw call на тип).
var _tree_trunks: Array[Transform3D] = []
var _tree_crowns: Array[Transform3D] = []
var _rock_transforms: Array[Transform3D] = []
var _grass_transforms: Array[Transform3D] = []
var _cliff_transforms: Array[Transform3D] = []
var _fence_rails: Array[Transform3D] = []

# Debug mode — отключить перед релизом.
@export var debug_mode: bool = true
var is_world_ready: bool = false


func _ready() -> void:
	add_to_group("main")
	InputSetup.ensure_actions()

	# Менеджер целей уровня (Decoupling): единственный источник истины по прогрессу.
	# TargetManager — автолоад, не создаём заново.
	target_manager = TargetManager
	target_manager.total_targets = TOTAL_ENEMIES

	RenderingServer.set_default_clear_color(Color(0.015, 0.02, 0.045))
	_setup_environment()
	_setup_lights()
	_setup_gpu_particle_collisions()
	_build_ground()
	_build_village()
	_build_terrain()
	_spawn_player()
	_spawn_enemies()
	
	# 3D-системы — ПОСЛЕ спавна игрока (нужна ссылка на player).
	_setup_3d_systems()

	ui.set_score(0, TOTAL_ENEMIES)
	ui.reset_rhythm()
	ui.set_hint("Зачисти деревню от роботов. WASD — ходить · ЛКМ — удар · Space/ПКМ — рывок")
	_connect_signals()

	# Диагностический авто-тест смерти (ТОЛЬКО по флагу --auto-die-test):
	# headless-прогон доводит игру до GAME_OVER, чтобы однократный аудит
	# графического конвейера BugTracker снял полный дамп UI-иерархии.
	if OS.is_debug_build() and OS.get_cmdline_user_args().has("--auto-die-test"):
		BugTracker.step("[AI-DIAGNOSTICS]: auto-die-test armed (player will die in 1.2 s).")
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			if is_instance_valid(player) and player.alive:
				player.take_damage(99999.0)
		)

	# Твин-стик слашер: игра сразу стартует в GAMEPLAY.
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)
	ui.show_context_hint("Зачисти деревню: 8 роботов. ЛКМ — бить, Space/ПКМ — рывок.", 4.0)

	# Уровень подписывается на шину для триггера финала и Camera Juicing.
	if is_instance_valid(EventBus):
		EventBus.level_completed.connect(_on_all_targets_cleared)
		EventBus.camera_impulse_requested.connect(_on_camera_impulse)

	# Debug state — отладочная информация.
	if debug_mode and OS.is_debug_build():
		debug_state()

	is_world_ready = true


func debug_state() -> void:
	if not debug_mode or not OS.is_debug_build():
		return
	print("=== WORLD STATE ===")
	print("World ready: ", is_world_ready)
	print("Player valid: ", is_instance_valid(player))
	print("Enemies: ", get_tree().get_nodes_in_group("enemies").size())
	print("Target manager: ", is_instance_valid(target_manager))


func _connect_signals() -> void:
	# Только владельческие коннекты уровня (жизненный цикл игрока).
	player.died.connect(_on_player_died)
	player.dash_started.connect(_on_dash_started)


# ------------------------------------------------------------------ 3D-системы

func _setup_3d_systems() -> void:
	# Аудио.
	audio_manager = Audio3DManager.new()
	add_child(audio_manager)
	audio_manager.load_audio_assets()
	
	# Анимации игрока.
	animation_controller = PlayerAnimationController.new(player)
	animation_controller.name = "PlayerAnimationController"
	player.add_child(animation_controller)
	# Контроллер игрока сам управляет позами — отдаём ему ссылку.
	player.set(&"_anim", animation_controller)
	
	# Лут.
	loot_manager = LootSystem.new()
	loot_manager.name = "LootSystem"
	add_child(loot_manager)
	
	# Миникарта.
	minimap = MinimapRadar.new()
	minimap.name = "MinimapRadar"
	# Добавить в UI CanvasLayer.
	if is_instance_valid(ui):
		ui.add_child(minimap)
	
	# Постобработка.
	post_fx = PostProcessingFX.new()
	post_fx.name = "PostProcessingFX"
	add_child(post_fx)
	
	BugTracker.step("All 3D systems initialized: Audio/Animation/Loot/Minimap/PostFX.")


# ------------------------------------------------------------------ графика

func _setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	add_child(env_node)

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


func _setup_lights() -> void:
	var lighting := Node3D.new()
	lighting.name = "Lighting"
	add_child(lighting)

	# Жёсткий лунный свет с длинными тенями.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-52, -28, 0)
	moon.light_energy = 1.35
	moon.light_color = Color(0.66, 0.72, 0.9)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	lighting.add_child(moon)


# ------------------------------------------------------------------ земля и деревня

func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	world_node.add_child(ground)

	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.13, 0.12, 0.1)
	soil.roughness = 1.0

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	# Толщина 2.0 м: физический движок гарантированно фиксирует столкновение,
	# игрок не проваливается под карту при микро-задержке инициализации сервера.
	box.size = Vector3(90.0, 2.0, 90.0)
	box.material = soil
	mesh.mesh = box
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
		rb.material = road_mat
		road.mesh = rb
		road.position = cfg.pos
		world_node.add_child(road)


func _build_village() -> void:
	# --- Избы (корпус + двускатная крыша) с коллизиями.
	_build_house(Vector3(-7.0, 0.0, -5.0), 0.0)
	_build_house(Vector3(8.0, 0.0, -9.0), PI * 0.25)

	# --- Фонарные столбы (ртутный свет, мигание) вдоль дорог.
	for pos in [Vector3(-9, 0, -3), Vector3(0, 0, 5), Vector3(9, 0, 3), Vector3(5, 0, -9), Vector3(-5, 0, -11)]:
		_build_lamp(pos)

	# --- Костры в бочках — тёплые пятна света среди холода.
	for pos in [Vector3(-11, 0, 4), Vector3(11, 0, -4), Vector3(0, 0, 11)]:
		_build_fire_barrel(pos)

	# Деревья и забор собираются через MultiMesh в _build_terrain().

	# --- Ящики и бочки у изб.
	for pos in [Vector3(-5, 0, -3), Vector3(9.5, 0, -7.5), Vector3(6.5, 0, -10.5)]:
		_build_crate(pos)


func _build_house(pos: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	world_node.add_child(body)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.32, 0.26, 0.19)
	wall_mat.roughness = 0.9
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.24, 0.23, 0.22)
	roof_mat.roughness = 0.7

	# Стены.
	var walls := MeshInstance3D.new()
	var wb := BoxMesh.new()
	wb.size = Vector3(4.2, 2.6, 3.6)
	wb.material = wall_mat
	walls.mesh = wb
	walls.position.y = 1.3
	body.add_child(walls)
	# Крыша (низкополигональная призма).
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(4.6, 1.4, 4.0)
	prism.material = roof_mat
	roof.mesh = prism
	roof.position.y = 2.9
	body.add_child(roof)
	# Свет в окне — жёлтый прямоугольник с эмиссией.
	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color(1.0, 0.8, 0.45)
	win_mat.emission_enabled = true
	win_mat.emission = Color(1.0, 0.7, 0.35)
	win_mat.emission_energy_multiplier = 2.0
	var win := MeshInstance3D.new()
	var wnb := BoxMesh.new()
	wnb.size = Vector3(0.55, 0.5, 0.05)
	wnb.material = win_mat
	win.mesh = wnb
	win.position = Vector3(0.0, 1.4, -1.81)
	body.add_child(win)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.6, 3.4, 4.0)
	col.shape = shape
	col.position.y = 1.7
	body.add_child(col)


func _build_lamp(pos: Vector3) -> void:
	var pole := StaticBody3D.new()
	pole.position = pos
	world_node.add_child(pole)

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.17, 0.19)
	metal.metallic = 0.7
	metal.roughness = 0.5

	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.1
	cm.height = 3.4
	cm.radial_segments = 8
	cm.material = metal
	shaft.mesh = cm
	shaft.position.y = 1.7
	pole.add_child(shaft)

	# Лампа-шар с эмиссией.
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(0.95, 0.9, 0.6)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(0.9, 0.85, 0.5)
	lamp_mat.emission_energy_multiplier = 3.0
	var lamp := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.22
	sp.height = 0.44
	sp.radial_segments = 6
	sp.rings = 4
	sp.material = lamp_mat
	lamp.mesh = sp
	lamp.position.y = 3.35
	pole.add_child(lamp)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 3.4
	shape.radius = 0.15
	col.shape = shape
	col.position.y = 1.7
	pole.add_child(col)

	# Ртутный свет — холодно-зелёный, мигающий. ТЕНИ ВЫКЛЮЧЕНЫ: 5 фонарей +
	# 3 костра с тенями = 8 теневых куб-мапов омни-светов, которые удваивают
	# геометрию (draw calls 933, primitives 632k) и дают артефактные полосы.
	# Глубину дают SSAO + единственная тень луны.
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
	_lamp_lights.append(light)


func _build_fire_barrel(pos: Vector3) -> void:
	var barrel := StaticBody3D.new()
	barrel.position = pos
	world_node.add_child(barrel)

	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(0.3, 0.2, 0.14)
	rust.metallic = 0.6
	rust.roughness = 0.8

	var b := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.45
	bm.bottom_radius = 0.45
	bm.height = 0.95
	bm.radial_segments = 8
	bm.material = rust
	b.mesh = bm
	b.position.y = 0.48
	barrel.add_child(b)

	# Тлеющие угли.
	var ember := MeshInstance3D.new()
	var es := SphereMesh.new()
	es.radius = 0.18
	es.height = 0.36
	es.radial_segments = 6
	es.rings = 3
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.45, 0.1)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.4, 0.08)
	ember_mat.emission_energy_multiplier = 3.0
	es.material = ember_mat
	ember.mesh = es
	ember.position.y = 1.0
	barrel.add_child(ember)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = 0.95
	shape.radius = 0.45
	col.shape = shape
	col.position.y = 0.48
	barrel.add_child(col)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.58, 0.22)
	light.light_energy = 5.5
	light.omni_range = 11.0
	light.shadow_enabled = false
	# Умеренная инжекция: мягкие лучи костра без артефактов тумана.
	light.light_volumetric_fog_energy = 0.4
	light.position.y = 1.1
	barrel.add_child(light)
	_lamp_lights.append(light)


## Коммит массива трансформов в один MultiMeshInstance3D (1 draw call вместо N).
func _commit_multimesh(base_mesh: PrimitiveMesh, transforms: Array[Transform3D]) -> void:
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
	world_node.add_child(mmi)


func _build_crate(pos: Vector3) -> void:
	var crate := StaticBody3D.new()
	crate.position = pos
	world_node.add_child(crate)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.21, 0.12)
	wood.roughness = 1.0
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.9, 0.9)
	bm.material = wood
	m.mesh = bm
	m.position.y = 0.45
	crate.add_child(m)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 0.9, 0.9)
	col.shape = shape
	col.position.y = 0.45
	crate.add_child(col)


# ------------------------------------------------------------------ актёры

func _spawn_player() -> void:
	player = AdvancedPlayerController.new()
	player.name = "Player"
	# Фикс проваливания: спавним на 0.5 м выше плоскости коллизии пола.
	player.position = Vector3(0.0, 0.5, 0.0)
	actors_node.add_child(player)
	# Прямая ссылка на автономную камеру внутри CameraRig игрока.
	camera_ref = player.get_node("CameraRig/Camera3D") as AdvancedCamera3D
	ui.set_player_hp(player.hp, player.MAX_HP)


func _spawn_enemies() -> void:
	var spots := [
		Vector3(6, 0, 6), Vector3(-7, 0, 7), Vector3(9, 0, -6), Vector3(-9, 0, -8),
		Vector3(12, 0, 10), Vector3(-12, 0, 4), Vector3(3, 0, 12), Vector3(-5, 0, -13),
	]
	for i in range(TOTAL_ENEMIES):
		var e := Enemy.new()
		e.name = "Enemy%d" % (i + 1)
		e.position = spots[i]
		actors_node.add_child(e)
		enemies.append(e)
		# Босс-бар реактивно управляется шиной (EventBus.enemy_damaged).
		e.died.connect(_on_enemy_died)


# ------------------------------------------------------------------ бой и интерфейс

func _on_enemy_died(enemy: Enemy) -> void:
	# Аппаратный сочный воксельный взрыв на GPU (ноль нагрузки на CPU-физику).
	_spawn_voxel_explosion_gpu(enemy.global_position)
	
	# Спавнить лут.
	if is_instance_valid(loot_manager):
		var loot_type := LootSystem.LootType.HEALTH_POTION if randf() < 0.4 else LootSystem.LootType.COIN
		loot_manager.spawn_loot(enemy.global_position, loot_type, 1)
	
	# Воспроизвести звук смерти.
	if is_instance_valid(audio_manager):
		audio_manager.play_enemy_death(enemy.global_position)
	
	if is_instance_valid(camera_ref):
		camera_ref.apply_impulse_shake(0.5)
	GameManager.hitstop()
	target_manager.register_target_destruction(enemy)


func _on_all_targets_cleared() -> void:
	if not game_over_flag:
		game_over_flag = true
		# Экран победы реактивно показывает сам UI по сигналу шины level_completed.
		GameStateManager.change_state(GameStateManager.GameState.GAME_OVER)


func _on_camera_impulse(_direction: Vector3, strength: float) -> void:
	# Camera Juicing: автономная камера получает тряску через публичный API.
	# Направленный толчок игнорируется — позицией управляет сама AdvancedCamera3D.
	if is_instance_valid(camera_ref):
		camera_ref.apply_impulse_shake(strength * 2.0)
	
	# Применить постобработку при ударе.
	if is_instance_valid(post_fx):
		post_fx.apply_game_effects()


func _on_dash_started(_direction: Vector3) -> void:
	if not _toast_flags["dash"]:
		_toast_flags["dash"] = true
		ui.show_context_hint("Рывок: I-Frames! Проходишь сквозь атаки роботов.")


func _on_player_died() -> void:
	if not game_over_flag:
		game_over_flag = true
		# GAME_OVER-экран реактивно показывает сам UI по сигналу шины player_died.
		GameStateManager.change_state(GameStateManager.GameState.GAME_OVER)


func _process(delta: float) -> void:
	# Мигание ртутных фонарей и костров.
	_lamp_timer -= delta
	if _lamp_timer <= 0.0:
		_lamp_timer = 0.12
		for light in _lamp_lights:
			if is_instance_valid(light):
				light.light_energy = light.light_energy * randf_range(0.86, 1.14)
	
	# Звуки шагов игрока.
	if is_instance_valid(audio_manager) and is_instance_valid(player) and player.alive:
		if player.velocity.length() > 1.0:
			audio_manager.play_step(player.global_position, delta)


# ------------------------------------------------------------------ рельеф и растительность

## Материал с вершинным шейдером ветра — живые кроны и трава вместо кладбища геометрии.
func _make_wind_material(base_color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/wind.gdshader")
	mat.set_shader_parameter("albedo", base_color)
	return mat


func _build_terrain() -> void:
	# Холмы — перепады высот (крупные объекты, остаются отдельными мешами).
	for cfg in [
		{ "pos": Vector3(-18, -0.6, -17), "r": 7.0, "h": 1.6, "col": Color(0.12, 0.14, 0.1) },
		{ "pos": Vector3(19, -0.5, 15), "r": 8.0, "h": 1.4, "col": Color(0.11, 0.13, 0.09) },
		{ "pos": Vector3(21, -0.4, -14), "r": 6.0, "h": 1.2, "col": Color(0.13, 0.12, 0.1) },
		{ "pos": Vector3(-21, -0.5, 12), "r": 7.0, "h": 1.5, "col": Color(0.12, 0.13, 0.11) },
	]:
		_build_hill(cfg.pos, cfg.r, cfg.h, cfg.col)

	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	# --- Камни: 1 MultiMesh вместо 16 MeshInstance3D.
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 2.0
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 5
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.25, 0.26, 0.28)
	rock_mat.roughness = 0.95
	rock_mesh.material = rock_mat
	for i in range(16):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(4.0, 20.0)
		var p := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		var r := rng.randf_range(0.35, 1.1)
		var b := Basis.IDENTITY.rotated(Vector3.UP, rng.randf_range(-PI, PI))
		b = b.scaled(Vector3(r, r * 0.7, r))
		_rock_transforms.append(Transform3D(b, p + Vector3(0, r * 0.7, 0)))
	_commit_multimesh(rock_mesh, _rock_transforms)

	# --- Трава: 1 MultiMesh вместо 144 лезвий (шейдер ветра работает в MultiMesh).
	var blade_mesh := CylinderMesh.new()
	blade_mesh.top_radius = 0.015
	blade_mesh.bottom_radius = 0.035
	blade_mesh.height = 0.8
	blade_mesh.radial_segments = 5
	var grass_mat := _make_wind_material(Color(0.12, 0.22, 0.11))
	blade_mesh.material = grass_mat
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
	_commit_multimesh(blade_mesh, _grass_transforms)

	# --- Скалы: 1 MultiMesh + коллизии-оболочки на периметре карты.
	var cliff_mesh := SphereMesh.new()
	cliff_mesh.radius = 4.0
	cliff_mesh.height = 8.0
	cliff_mesh.radial_segments = 7
	cliff_mesh.rings = 3
	var cliff_mat := StandardMaterial3D.new()
	cliff_mat.albedo_color = Color(0.16, 0.17, 0.19)
	cliff_mat.roughness = 1.0
	cliff_mesh.material = cliff_mat
	for i in range(14):
		var ang := TAU * float(i) / 14.0
		var p := Vector3(cos(ang) * 41.0, 0.0, sin(ang) * 41.0)
		var h := rng.randf_range(2.5, 4.5)
		var b := Basis(Vector3.UP, ang).scaled(Vector3(1.4, 1.0, 0.8))
		_cliff_transforms.append(Transform3D(b, p + Vector3(0, h * 0.4, 3.5)))
		var sb := StaticBody3D.new()
		sb.position = p + Vector3(0, h * 0.4, 3.5)
		sb.rotation.y = ang
		world_node.add_child(sb)
		var col := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = 4.0
		col.shape = shape
		col.scale = Vector3(1.4, 1.0, 0.8)
		sb.add_child(col)
	_commit_multimesh(cliff_mesh, _cliff_transforms)

	# --- Деревья: 2 MultiMesh (стволы + кроны) и капсульные коллизии стволов.
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 2.2
	trunk_mesh.radial_segments = 8
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.2, 0.13, 0.08)
	trunk_mat.roughness = 1.0
	trunk_mesh.material = trunk_mat
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.25
	crown_mesh.height = 2.2
	crown_mesh.radial_segments = 6
	crown_mesh.rings = 4
	var leaf_mat := _make_wind_material(Color(0.1, 0.19, 0.12))
	crown_mesh.material = leaf_mat
	var tree_spots := [
		Vector3(-14, 0, -13), Vector3(-16, 0, 6), Vector3(-12, 0, 12),
		Vector3(13, 0, 13), Vector3(16, 0, -11), Vector3(14, 0, 2),
		Vector3(6, 0, -15), Vector3(-6, 0, 14), Vector3(-13, 0, -2),
		Vector3(11, 0, 9), Vector3(-3, 0, -15), Vector3(17, 0, 5),
	]
	for t in tree_spots:
		var s := rng.randf_range(0.8, 1.5)
		_tree_trunks.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), Vector3(t.x, 1.1 * s, t.z)))
		_tree_crowns.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s * 0.85, s)), Vector3(t.x, 3.0 * s, t.z)))
		var sb := StaticBody3D.new()
		sb.position = t
		world_node.add_child(sb)
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.height = 3.4 * s
		shape.radius = 0.9 * s
		col.shape = shape
		col.position.y = 1.7 * s
		sb.add_child(col)
	_commit_multimesh(trunk_mesh, _tree_trunks)
	_commit_multimesh(crown_mesh, _tree_crowns)

	# --- Забор: рейки одним MultiMesh (коллизии остаются у земли).
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(3.2, 0.08, 0.1)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.24, 0.17, 0.1)
	wood.roughness = 1.0
	rail_mesh.material = wood
	for i in range(-12, 13, 3):
		if i == 0:
			continue
		for y in [0.5, 1.0, 1.5]:
			_fence_rails.append(Transform3D(Basis.IDENTITY, Vector3(float(i), y, 12.0)))
	_commit_multimesh(rail_mesh, _fence_rails)


func _build_hill(pos: Vector3, radius: float, height: float, col: Color) -> void:
	var hill := StaticBody3D.new()
	hill.position = pos
	world_node.add_child(hill)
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
func _setup_gpu_particle_collisions() -> void:
	var gpu_col := GPUParticlesCollisionBox3D.new()
	gpu_col.name = "GlobalVoxelParticleCollision"
	gpu_col.size = Vector3(95.0, 2.0, 95.0)
	gpu_col.position = Vector3(0.0, -1.0, 0.0)
	world_node.add_child(gpu_col)


## Аппаратный воксельный взрыв: обломки робота отскакивают от земли на GPU.
func _spawn_voxel_explosion_gpu(pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.name = "VoxelExplosion_GPU"
	p.position = pos + Vector3(0.0, 1.0, 0.0)
	p.one_shot = true
	p.emitting = true
	p.amount = 32
	p.lifetime = 1.5
	p.explosiveness = 1.0

	var voxel_mesh := BoxMesh.new()
	voxel_mesh.size = Vector3(0.25, 0.25, 0.25)

	var shard_mat := StandardMaterial3D.new()
	shard_mat.albedo_color = Color(0.14, 0.15, 0.18) if randf() > 0.4 else Color(1.0, 0.22, 0.12)
	shard_mat.metallic = 0.8
	shard_mat.roughness = 0.4
	shard_mat.emission_enabled = true
	shard_mat.emission = Color(1.0, 0.2, 0.05) if shard_mat.albedo_color.r > 0.5 else Color.BLACK
	shard_mat.emission_energy_multiplier = 4.0
	shard_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	voxel_mesh.material = shard_mat
	p.draw_pass_1 = voxel_mesh

	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.gravity = Vector3(0.0, -14.0, 0.0)
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 8.0
	pm.angular_velocity_min = 45.0
	pm.angular_velocity_max = 180.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.damping_min = 0.5
	pm.damping_max = 1.5

	# Физические отскоки на чипе видеокарты (лечение Physics Overload).
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pm.collision_friction = 0.35
	pm.collision_bounce = 0.4

	p.process_material = pm
	actors_node.add_child(p)

	# Безопасный таймер: валидация ссылки перед удалением (защита от Ctrl+R
	# и перезагрузки сцены, когда нода уже уничтожена — нет nullptr-краша).
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
