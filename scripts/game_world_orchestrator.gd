extends Node3D
## «ДРОЖЬ» — world.gd: оркестратор сцены. Настраивает порядок инициализации
## (InputSetup → TargetManager → мир → игрок → враги → 3D-системы), связывает
## сигналы боя с интерфейсом через GameManager. Само построение мира вынесено в
## WorldBuilder (scripts/world/world_construction_builder.gd), спавн актёров — в ActorSpawner
## (scripts/spawning/actor_spawner.gd).

const TOTAL_ENEMIES := 8

@onready var world_node: Node3D = $World
@onready var actors_node: Node3D = $Actors
@onready var world_builder: WorldBuilder = $WorldBuilder
@onready var actor_spawner: ActorSpawner = $ActorSpawner

var player: AdvancedPlayerController
var enemies: Array[Enemy] = []
var game_over_flag := false
var _pending_restore: Dictionary = {}
var target_manager: TargetManager
var _toast_flags: Dictionary[String, bool] = { "dash": false }

# Автономная камера (AdvancedCamera3D): уровень держит прямую ссылку для
# Camera Juicing через публичный API apply_impulse_shake().
var camera_ref: AdvancedCamera3D

# Новые 3D-системы.
var audio_manager: Audio3DManager
var loot_manager: LootSystem
var minimap: MinimapRadar
var post_fx: PostProcessingFX

var _lamp_timer := 0.0
## Локальный RNG для _process(): глобальные randf()/randf_range() в доменной
## логике горячего пути — антипаттерн (недетерминированность, пересечения
## с другими системами). Cached RNG изолирует мерцание ламп.
var _lamp_rng := RandomNumberGenerator.new()
## Локальный RNG для дропа лута: тоже доменная логика в _on_enemy_died.
var _drop_rng := RandomNumberGenerator.new()

# Кэш ресурсов воксельного взрыва (создаются один раз, переиспользуются).
var _explosion_mesh_gray: BoxMesh
var _explosion_mesh_hot: BoxMesh
var _explosion_process_material: ParticleProcessMaterial

## Сид процедурной раскладки: 0 — новый мир на каждый запуск, иначе —
## детерминированный посёлок (тесты фиксируют сид для стабильности).
@export var world_seed: int = 0

# Debug mode — отключить перед релизом.
@export var debug_mode: bool = true
var is_world_ready: bool = false

## Включить процедурную тестовую локацию «Поле» как часть этого мира.
@export var enable_procedural_field: bool = false
## Ссылка на инстанс TestFieldLocation (заполняется при включении).
var test_field_location: TestFieldLocation = null


func _ready() -> void:
	add_to_group("main")
	InputSetup.ensure_actions()
	_lamp_rng.seed = Time.get_ticks_msec()
	_drop_rng.seed = Time.get_ticks_msec() + 1

	# Восстановление из сохранения (запуск через «Продолжить»): сид мира
	# обязан примениться ДО генерации раскладки.
	var load_data: Dictionary = GameFlow.take_pending_load()
	if not load_data.is_empty():
		world_seed = int(load_data.get("world_seed", world_seed))
		_pending_restore = load_data

	# Менеджер целей уровня (Decoupling): единственный источник истины по прогрессу.
	# TargetManager — автолоад, не создаём заново.
	target_manager = TargetManager
	target_manager.reset(TOTAL_ENEMIES)

	# Передача зависимостей подсистемам: мир строит WorldBuilder, актёров — ActorSpawner.
	world_builder.initialize(self, world_node)
	actor_spawner.initialize(actors_node, TOTAL_ENEMIES)
	# Процедурная локация: детерминированный план по сиду (0 — случайный мир).
	world_builder.generate_layout(_resolve_world_seed())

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

	_setup_test_field_location()

	_connect_signals()

	# Диагностический авто-тест смерти (ТОЛЬКО по флагу --auto-die-test):
	# headless-прогон доводит игру до GAME_OVER, чтобы однократный аудит
	# графического конвейера BugTracker снял полный дамп UI-иерархии.
	if OS.is_debug_build() and OS.get_cmdline_user_args().has("--auto-die-test"):
		BugTracker.step("[AI-DIAGNOSTICS]: auto-die-test armed (player will die in 1.2 s).")
		get_tree().create_timer(1.2).timeout.connect(_on_auto_die_test)

	# Твин-стик слашер: игра сразу стартует в GAMEPLAY.
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)
	# LEGACY: ui.show_context_hint(...) — через InteractionPrompt/EventBus.

	# Уровень подписывается на шину для триггера финала и Camera Juicing.
	if is_instance_valid(EventBus):
		EventBus.level_completed.connect(_on_all_targets_cleared)
		EventBus.camera_impulse_requested.connect(_on_camera_impulse)

	# Восстановить состояние игрока/монет — после спавна и связей.
	if not _pending_restore.is_empty():
		_apply_restore(_pending_restore)
		_pending_restore = {}

	# Debug state — отладочная информация.
	if debug_mode and OS.is_debug_build():
		debug_state()

	is_world_ready = true

	# Debug overlay — FPS/DC/Primitives в реальном времени.
	if debug_mode and OS.is_debug_build():
		_spawn_perf_overlay()


## Сид мира: --world-seed=N в аргументах после "--", иначе @export world_seed.
func _resolve_world_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world-seed="):
			return maxi(int(arg.trim_prefix("--world-seed=")), 0)
	return world_seed


## Применить восстановленное состояние игрока (после спавна и связей).
func _apply_restore(data: Dictionary) -> void:
	if is_instance_valid(player):
		player.position = data.get("player_pos", player.global_position)
		player.hp = float(data.get("player_hp", player.MAX_HP))
		EventBus.player_hp_changed.emit(player.hp, player.MAX_HP)


## Снимок игры для SaveManager (кнопка «Сохранить» в паузе).
func get_save_data() -> Dictionary:
	return {
		"world_seed": world_builder.get_seed(),
		"scene_path": "res://scenes/world.tscn",
		"playtime": GameFlow.playtime,
		"player_hp": player.hp,
		"player_pos": player.global_position,
		"coins": InventoryManager.count_of(&"coin") * 10,
		# Дельты мира относительно генерации (формат v2): прогресс зачистки.
		# На загрузке НЕ применяется — враги респавнятся по сиду; поле — задел
		# под разрушаемые объекты (removed/opened списки).
		"world_state": { "cleared_targets": target_manager.cleared_targets },
	}


func debug_state() -> void:
	if not debug_mode or not OS.is_debug_build():
		return
	print("=== WORLD STATE ===")
	print("World ready: ", is_world_ready)
	print("Player valid: ", is_instance_valid(player))
	print("Enemies: ", get_tree().get_nodes_in_group("enemies").size())
	print("Target manager: ", is_instance_valid(target_manager))


func _connect_signals() -> void:
	# Все коннекты через шину — единый источник сигналов.
	if is_instance_valid(EventBus):
		EventBus.player_died.connect(_on_player_died)
		EventBus.player_dash_started.connect(_on_dash_started)


# ------------------------------------------------------------------ 3D-системы

func _setup_3d_systems() -> void:
	# Аудио.
	audio_manager = Audio3DManager.new()
	add_child(audio_manager)
	audio_manager.load_audio_assets()
	
	# Анимации игрока: PlayerAnimationController создаётся и настраивается
	# в AdvancedPlayerController._ready() — здесь дублировать нельзя.
	
	# Лут.
	loot_manager = LootSystem.new()
	loot_manager.name = "LootSystem"
	add_child(loot_manager)
	
	# Миникарта — теперь часть HUDManager (ui/hud/hud_overall_manager.gd).
	# LEGACY: ui.add_child(minimap) — убрано, HUD через HUDManager.
	minimap = MinimapRadar.new()
	minimap.name = "MinimapRadar"
	
	# Постобработка.
	post_fx = PostProcessingFX.new()
	post_fx.name = "PostProcessingFX"
	add_child(post_fx)
	
	BugTracker.step("All 3D systems initialized: Audio/Animation/Loot/Minimap/PostFX.")


# ------------------------------------------------------------------ оркестрация (делегирование в подсистемы)

func _setup_environment() -> void:
	world_builder.setup_environment()


func _setup_lights() -> void:
	world_builder.setup_lights()


func _setup_gpu_particle_collisions() -> void:
	world_builder.setup_gpu_particle_collisions()


func _build_ground() -> void:
	world_builder.build_ground()


func _build_village() -> void:
	world_builder.build_village()


func _build_terrain() -> void:
	world_builder.build_terrain()


func _spawn_player() -> void:
	player = actor_spawner.spawn_player()
	# Прямая ссылка на автономную камеру внутри CameraRig игрока.
	camera_ref = player.get_node("CameraRig/Camera3D") as AdvancedCamera3D


func _spawn_enemies() -> void:
	# Точки спавна — из процедурной раскладки мира (свободные пятна на кольце).
	enemies = actor_spawner.spawn_enemies(world_builder.get_enemy_spawn_points())
	# Босс-бар реактивно управляется шиной (EventBus.enemy_damaged).
	# Смерть врага — через шину, а не прямые коннекты.
	if is_instance_valid(EventBus):
		EventBus.enemy_died.connect(_on_enemy_died)


# ------------------------------------------------------------------ бой и интерфейс

func _on_enemy_died(enemy: Enemy) -> void:
	# Аппаратный сочный воксельный взрыв на GPU (ноль нагрузки на CPU-физику).
	_spawn_voxel_explosion_gpu(enemy.global_position)
	
	# Спавнить лут.
	if is_instance_valid(loot_manager):
		var loot_type := LootSystem.LootType.HEALTH_POTION if _drop_rng.randf() < 0.4 else LootSystem.LootType.COIN
		loot_manager.spawn_loot(enemy.global_position, loot_type, 1)
	
	# Воспроизвести звук смерти.
	if is_instance_valid(audio_manager):
		audio_manager.play_enemy_death(enemy.global_position)
	
	if is_instance_valid(camera_ref):
		camera_ref.apply_impulse_shake(0.5)
	# Регистрация цели ПЕРЕД hit-stop'ом: на последнем убийстве регистрация
	# переводит игру в GAME_OVER, и hit-stop (см. guard в GameManager) уже не
	# включается — экран победы не появляется в замедлившемся времени.
	target_manager.register_target_destruction(enemy)
	GameManager.apply_hitstop()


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
	# Toast-подсказка при первом рывке за сцену.
	if not _toast_flags["dash"]:
		_toast_flags["dash"] = true
		# LEGACY: ui.show_context_hint(...) — через InteractionPrompt/EventBus.


func _on_player_died() -> void:
	if not game_over_flag:
		game_over_flag = true
		# GAME_OVER-экран реактивно показывает сам UI по сигналу шины player_died.
		GameStateManager.change_state(GameStateManager.GameState.GAME_OVER)


func _process(delta: float) -> void:
	# Мигание ртутных фонарей и костров (массив ламп держит WorldBuilder).
	_lamp_timer -= delta
	if _lamp_timer <= 0.0:
		_lamp_timer = 0.12
		for light in world_builder.get_lamp_lights():
			if is_instance_valid(light):
				light.light_energy = light.light_energy * _lamp_rng.randf_range(0.86, 1.14)
	
	# Звуки шагов игрока — только на земле (не в воздухе при рывке/падении).
	if is_instance_valid(audio_manager) and is_instance_valid(player) and player.alive and player.is_on_floor():
		if player.velocity.length() > 1.0:
			audio_manager.play_step(player.global_position)


## Аппаратный воксельный взрыв: обломки робота отскакивают от земли на GPU.
## Меши и материал частиц переиспользуются — на каждый взрыв создаётся только
## лёгкий узел GPUParticles3D (ноль аллокаций ресурсов в горячем пути боя).
func _spawn_voxel_explosion_gpu(pos: Vector3) -> void:
	_ensure_explosion_resources()

	var p := GPUParticles3D.new()
	p.name = "VoxelExplosion_GPU"
	p.position = pos + Vector3(0.0, 1.0, 0.0)
	p.one_shot = true
	p.emitting = true
	p.amount = 32
	p.lifetime = 1.5
	p.explosiveness = 1.0
	p.draw_pass_1 = _explosion_mesh_hot if _drop_rng.randf() > 0.4 else _explosion_mesh_gray
	p.process_material = _explosion_process_material
	actors_node.add_child(p)

	# Безопасный таймер: валидация ссылки перед удалением (защита от Ctrl+R
	# и перезагрузки сцены, когда нода уже уничтожена — нет nullptr-краша).
	# Используем is_instance_valid вместо != null: в Godot 4.7+ это единственный
	# надёжный способ проверить жив ли узел после сценариев перезагрузки.
	var tree := get_tree()
	if tree != null:
		tree.create_timer(2.5).timeout.connect(_on_explosion_cleanup.bind(p))


## Ленивая инициализация ресурсов взрыва: два варианта меша обломков
## (холодный серый и горячий красный) и общий ParticleProcessMaterial.
func _ensure_explosion_resources() -> void:
	if _explosion_process_material != null:
		return

	var gray_mat := StandardMaterial3D.new()
	gray_mat.albedo_color = Color(0.14, 0.15, 0.18)
	gray_mat.metallic = 0.8
	gray_mat.roughness = 0.4
	gray_mat.emission_enabled = true
	gray_mat.emission = Color.BLACK
	gray_mat.emission_energy_multiplier = 4.0
	gray_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	_explosion_mesh_gray = BoxMesh.new()
	_explosion_mesh_gray.size = Vector3(0.25, 0.25, 0.25)
	# У ресурса-меша нет set_surface_override_material (это метод
	# MeshInstance3D) — у PrimitiveMesh материал задаётся через .material.
	_explosion_mesh_gray.material = gray_mat

	var hot_mat := StandardMaterial3D.new()
	hot_mat.albedo_color = Color(1.0, 0.22, 0.12)
	hot_mat.metallic = 0.8
	hot_mat.roughness = 0.4
	hot_mat.emission_enabled = true
	hot_mat.emission = Color(1.0, 0.2, 0.05)
	hot_mat.emission_energy_multiplier = 4.0
	hot_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	_explosion_mesh_hot = BoxMesh.new()
	_explosion_mesh_hot.size = Vector3(0.25, 0.25, 0.25)
	_explosion_mesh_hot.material = hot_mat

	_explosion_process_material = ParticleProcessMaterial.new()
	_explosion_process_material.direction = Vector3.UP
	_explosion_process_material.spread = 180.0
	_explosion_process_material.gravity = Vector3(0.0, -14.0, 0.0)
	_explosion_process_material.initial_velocity_min = 4.0
	_explosion_process_material.initial_velocity_max = 8.0
	_explosion_process_material.angular_velocity_min = 45.0
	_explosion_process_material.angular_velocity_max = 180.0
	_explosion_process_material.scale_min = 0.6
	_explosion_process_material.scale_max = 1.3
	_explosion_process_material.damping_min = 0.5
	_explosion_process_material.damping_max = 1.5
	_explosion_process_material.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	_explosion_process_material.collision_friction = 0.35
	_explosion_process_material.collision_bounce = 0.4


# ------------------------------------------------------------------ таймеры

## Авто-тест: убить игрока через 1.2 с (флаг --auto-die-test).
func _on_auto_die_test() -> void:
	if is_instance_valid(player) and player.alive:
		player.take_damage(99999.0)


## Очистить частицы взрыва по таймеру.
func _on_explosion_cleanup(p: GPUParticles3D) -> void:
	if is_instance_valid(p) and is_instance_valid(p.get_tree()):
		p.queue_free()


func _spawn_perf_overlay() -> void:
	"""Временный debug-overlay: FPS, DC, Primitives, Process/Phys ms."""
	var overlay_packed := preload("res://scenes/debug/perf_overlay.tscn")
	var overlay := overlay_packed.instantiate()
	add_child(overlay)


## Инстансирует сцену процедурной локации «Поле» и добавляет в мир.
#   Автоматически регистрируется в TestFieldAPI через _ready сцены.
func _setup_test_field_location() -> void:
	if not enable_procedural_field:
		return
	var packed := preload("res://scenes/locations/test_field_location.tscn")
	var instance := packed.instantiate()
	test_field_location = instance
	add_child(instance)
	print("[GameWorld] TestFieldLocation instantiated: ", instance.name)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
