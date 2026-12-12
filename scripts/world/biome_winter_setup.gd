extends Node3D
class_name WinterBiome
## ============================================================================
## ЗИМНИЙ БИОМ — финальная сборка (часть 3): чанковый мир + зимняя ночь.
## Прежняя статическая раскладка 23 типов заменена чанк-стримером (часть 2):
## объекты генерируются вокруг игрока по сиду мира и живут жизненным циклом
## чанков. Свет/туман/снегопад — эта часть.
## Запуск: godot --path . res://scenes/winter_biome.tscn
## или: run_game.bat --winter
## ============================================================================

const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const WinterEnvironment := preload("res://scripts/world/environment_winter_setup.gd")
const ChunkStreamer := preload("res://scripts/world/level_chunk_streamer.gd")
const Snowfall := preload("res://scripts/world/environment_snowfall.gd")
const FireFlicker := preload("res://scripts/world/environment_fire_flicker.gd")
const BiomeMap := preload("res://scripts/world/biome_definition_map.gd")
const ZoneLandmarks := preload("res://scripts/world/landmark_zone_placement.gd")
const WorldBuilder := preload("res://scripts/world/world_construction_builder.gd")
const ZoneSpawner := preload("res://scripts/world/actor_scene_spawner.gd")
const ActorSpawner := preload("res://scripts/spawning/actor_spawner.gd")
const MeshMerger := preload("res://scripts/world/props/mesh_merger_utils.gd")

const WORLD_SIZE: float = 500.0
## Игровая кромка единого мира: 180×180 по плану (вместо старых 95×95 у деревни).
const PLAY_HALF: float = 90.0
## 12 целей утверждены: деревня 2, лес 1, руины 3, болото 2, поля 2, ущелье 2.
const TOTAL_TARGETS: int = 12
## ОДИН параметр дальности: плотность тумана (WinterEnvironment) + LOD-дистанции
## чанков. При просадках FPS режем его, а не разрешение.
const VIEW_DISTANCE: float = 168.0

## Сид мира: 0 — новый мир на каждый запуск, иначе детерминированный.
@export var world_seed: int = 0

var _seed: int = 0
var _terrain: Node3D = null
## Единая карта зон: и рельеф (ущелье), и стример работают от неё.
var _biome: BiomeMap = null
## Ориентиры зон (по одному на зону, координаты из плана).
var _landmarks: ZoneLandmarks = null
## Деревня S0: раскладка WorldBuilder внутри зимнего мира.
var _village: Node3D = null
var _village_builder: WorldBuilder = null
## Цели-враги и их корень.
var _spawner: ZoneSpawner = null
var _actor_spawner: ActorSpawner = null
var _actors: Node3D = null
var _enemies: Array[Enemy] = []
var _player: AdvancedPlayerController = null
var _coins: int = 0
var _streamer: Node3D = null
var _snow: GPUParticles3D = null
var _flicker: Node3D = null
var _stats_label: Label = null
var _stats_timer: float = 0.0
## Игровые системы (порт из legacy-оркестратора): лут, звук, пост-FX, камера.
var _loot: LootSystem = null
var _audio: Audio3DManager = null
var _post_fx: PostProcessingFX = null
var _camera: AdvancedCamera3D = null


func _ready() -> void:
	# Цели выставляем ДО постройки HUD: стартовая надпись «ЗАЧИЩЕНО 0 / N»
	# берёт число из TargetManager и не должна показывать дефолтные 8.
	TargetManager.total_targets = TOTAL_TARGETS
	_seed = _resolve_seed()
	# Загрузка из сохранения: сид нужен ДО генерации рельефа, позиция игрока
	# применится после спавна (см. ниже).
	var load_data: Dictionary = GameFlow.take_pending_load()
	if not load_data.is_empty():
		_seed = int(load_data.get("world_seed", _seed))
	if _seed == 0:
		_seed = randi()

	_terrain = WinterTerrain.new()
	_terrain.name = "Terrain"
	add_child(_terrain)
	# Карта биомов создаётся ДО рельефа: модификатор высот ущелья S5 берётся
	# из неё и запекается в heightfield. Один и тот же экземпляр идёт стримеру,
	# поэтому карта зон и рельеф гарантированно не расходятся.
	_biome = BiomeMap.new()
	_biome.setup(_seed)
	_terrain.generate(_seed, func(x: float, z: float) -> float:
		return _biome.gorge_height(x, z))
	# Ориентиры ставим сразу после рельефа: их 6 на карту, они не живут в чанках.
	_landmarks = ZoneLandmarks.new()
	_landmarks.name = "ZoneLandmarks"
	add_child(_landmarks)
	_landmarks.build(_seed, _terrain)
	# Деревня S0 — ручная раскладка WorldBuilder на ровной площадке радиуса 26:
	# свой Environment деревни больше не создаётся, работает WinterEnvironment.
	_build_village()
	_build_bounds()

	# Пресет качества из настроек: дальность/туман/SSAO/снег/тени массовки.
	var profile: Dictionary = SettingsManager.get_quality_profile()
	var view_distance: float = float(profile.get("view_distance", VIEW_DISTANCE))

	# Окружение: небо, туман, glow, SSAO, луна, виньетка.
	WinterEnvironment.new().configure(self, view_distance, profile)

	_player = AdvancedPlayerController.new()
	_player.name = "Player"
	var spawn_pos := Vector3.ZERO
	if not load_data.is_empty():
		spawn_pos = load_data.get("player_pos", Vector3.ZERO)
	_player.position = Vector3(
		spawn_pos.x,
		_terrain.height_at(spawn_pos.x, spawn_pos.z) + 0.6,
		spawn_pos.z
	)
	add_child(_player)
	_setup_gameplay_systems()

	_flicker = FireFlicker.new()
	_flicker.name = "FireFlicker"
	add_child(_flicker)

	_streamer = ChunkStreamer.new()
	_streamer.name = "ChunkStreamer"
	add_child(_streamer)
	_streamer.set("fire_flicker", _flicker)
	_streamer.set("spawn_radius_chunks", int(profile.get("spawn_radius", 2)))
	_streamer.set("despawn_radius_chunks", int(profile.get("spawn_radius", 2)) + 1)
	_streamer.set("mass_shadows", bool(profile.get("mass_shadows", true)))
	_streamer.setup(_terrain, _player, _seed, _biome)
	# Прогрев без бюджета: чанки стоят ДО первого кадра — нет «падения в пустоту»
	# при загрузке из сохранения и при первом входе в мир.
	_streamer.tick_now()
	if not load_data.is_empty():
		_player.hp = float(load_data.get("player_hp", _player.hp))

	# Монеты: подписываемся на шину, чтобы _coins был актуален для сохранения.
	if EventBus != null:
		EventBus.player_coins_changed.connect(func(amount: int) -> void:
			_coins = amount
		)
		EventBus.player_hp_changed.emit(_player.hp, _player.MAX_HP)

	_snow = Snowfall.new()
	_snow.name = "Snowfall"
	add_child(_snow)
	_snow.amount = int(profile.get("snow", 900))
	_snow.attach_to(_player)

	_build_ui()
	_spawn_enemies()
	# Загрузка: прогресс зачистки и монеты применяются ПОСЛЕ спавна целей,
	# иначе _spawn_enemies() обнулит счётчик и HUD покажет 0 / N.
	if not load_data.is_empty():
		_apply_loaded_progress(load_data)
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)


## Восстановить прогресс из сейва: зачищенные цели, монеты, HUD.
## Убитые цели не возрождаются: их число равно cleared_targets, поэтому
## из пула спавна убираются первые N — мир остаётся проходимым.
func _apply_loaded_progress(load_data: Dictionary) -> void:
	var cleared: int = clampi(int(load_data.get("cleared_targets", 0)), 0, TargetManager.total_targets)
	if cleared > 0:
		TargetManager.cleared_targets = cleared
		# Убираем уже «убитых» из мира: иначе целей на карте больше, чем в счётчике.
		var removed: int = 0
		for enemy in _enemies.duplicate():
			if removed >= cleared:
				break
			if is_instance_valid(enemy):
				enemy.queue_free()
				removed += 1
		_enemies = _enemies.slice(removed) as Array[Enemy]
		EventBus.target_progress_changed.emit(cleared, TargetManager.total_targets)
	# Монеты применяются через шину: HUD сам подписан на player_coins_changed.
	_coins = int(load_data.get("coins", 0))
	EventBus.player_coins_changed.emit(_coins)


## Сид мира: --world-seed=N в аргументах после "--", иначе @export world_seed.
func _resolve_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world-seed="):
			return maxi(int(arg.trim_prefix("--world-seed=")), 0)
	return world_seed


## Невидимые стены по границе игровой зоны (180×180): за кромку не убежать.
## Территория за периметром остаётся дальней декорацией, но не играбельной.
func _build_bounds() -> void:
	var half: float = PLAY_HALF
	for axis in 2:
		for sign_side in [-1.0, 1.0]:
			var wall := StaticBody3D.new()
			wall.name = "Bound_%d_%d" % [axis, int(sign_side)]
			var col := CollisionShape3D.new()
			col.name = "Shape"
			var box := BoxShape3D.new()
			# Стена длиной 2×PLAY_HALF + запас, чтобы углы не просачивались.
			var span: float = PLAY_HALF * 2.0 + 8.0
			box.size = Vector3(2.0, 4.0, span) if axis == 0 else Vector3(span, 4.0, 2.0)
			col.shape = box
			col.position = Vector3(sign_side * (half - 1.0), 2.0, 0.0) if axis == 0 \
				else Vector3(0.0, 2.0, sign_side * (half - 1.0))
			wall.add_child(col)
			add_child(wall)


## Деревня S0 внутри единого мира: ручная раскладка на ровной площадке.
## Своего Environment у неё больше нет — работает WinterEnvironment.
func _build_village() -> void:
	_village = Node3D.new()
	_village.name = "Village_S0"
	add_child(_village)
	_village_builder = WorldBuilder.new()
	_village_builder.name = "VillageBuilder"
	add_child(_village_builder)
	_village_builder.initialize(self, _village)
	_village_builder.generate_layout(_seed)
	_village_builder.build_village()
	# 2b-lite для деревни: WorldBuilder собирает дома/фонари из десятков частей
	# прямо под корнем. Склеиваем ВСЁ дерево деревни по материалу и снимаем тени
	# с декоративных мешей: коллизии остаются в своих телах, DC падает в разы.
	MeshMerger.merge_children(_village)
	for mi in _village.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## HUD единого мира: один корень на всю игру, создаётся через HUDManager.
## Мир не настраивает виджеты напрямую — только эмитит события в EventBus.
func _build_ui() -> void:
	# HUDManager ставится один раз и переживает смену сцены.
	# add_child откладываем, чтобы не ловить "Parent node is busy" в _ready.
	call_deferred("_install_hud_root")


func _install_hud_root() -> void:
	# ЕДИНСТВЕННЫЙ вызов для инициализации HUD во всем проекте.
	HUDManager.install(get_tree().root)


## 12 целей-врагов по зонам. Цель уровня — все 12 убиты.
func _spawn_enemies() -> void:
	TargetManager.reset(TOTAL_TARGETS)

	_actors = Node3D.new()
	_actors.name = "Actors"
	add_child(_actors)

	_spawner = ZoneSpawner.new()
	_spawner.name = "ZoneSpawner"
	add_child(_spawner)

	_actor_spawner = ActorSpawner.new()
	_actor_spawner.name = "ActorSpawner"
	add_child(_actor_spawner)
	_actor_spawner.initialize(_actors, TOTAL_TARGETS)

	var points: Array[Vector3] = _spawner.build_points(_seed, _terrain, _biome)
	_enemies = _actor_spawner.spawn_enemies(points)
	if is_instance_valid(EventBus):
		EventBus.enemy_died.connect(_on_enemy_died)
	TargetManager.level_completed.connect(_on_all_targets_cleared)
	print("[UnifiedWorld] деревня S0 + %d целей в %d зонах" % [
		_enemies.size(), ZoneSpawner.PLAN.size()])


## Инициализация игровых систем: лут, звук, пост-FX, камера (порт из legacy-оркестратора).
func _setup_gameplay_systems() -> void:
	# Аудио.
	_audio = Audio3DManager.new()
	_audio.name = "Audio3DManager"
	add_child(_audio)
	_audio.load_audio_assets()

	# Лут (сам найдёт игрока через PlayerQuery в _ready).
	_loot = LootSystem.new()
	_loot.name = "LootSystem"
	add_child(_loot)

	# Постобработка.
	_post_fx = PostProcessingFX.new()
	_post_fx.name = "PostProcessingFX"
	add_child(_post_fx)

	# Ссылка на камеру игрока для тряски.
	_camera = _player.get_node_or_null("CameraRig/Camera3D") as AdvancedCamera3D
	if is_instance_valid(EventBus):
		EventBus.camera_impulse_requested.connect(_on_camera_impulse)


## Camera Juicing: тряска камеры + пост-FX при ударе/смерти врага.
func _on_camera_impulse(_dir: Vector3, strength: float) -> void:
	if is_instance_valid(_camera):
		_camera.apply_impulse_shake(strength * 2.0)
	if is_instance_valid(_post_fx):
		_post_fx.apply_game_effects()


## Все 12 целей зачищены — экран победы показывает HUDRoot по сигналу шины.
func _on_all_targets_cleared() -> void:
	GameStateManager.change_state(GameStateManager.GameState.GAME_OVER)


func _on_enemy_died(enemy: Enemy) -> void:
	# Спавнить лут (40% шанс зелья, иначе монета).
	if is_instance_valid(_loot):
		var loot_type := LootSystem.LootType.HEALTH_POTION if randf() < 0.4 else LootSystem.LootType.COIN
		_loot.spawn_loot(enemy.global_position, loot_type, 1)

	# Звук смерти врага.
	if is_instance_valid(_audio):
		_audio.play_enemy_death(enemy.global_position)

	# Тряска камеры + пост-FX.
	if is_instance_valid(EventBus):
		EventBus.camera_impulse_requested.emit(Vector3.ZERO, 0.5)

	TargetManager.register_target_destruction(enemy)
	_enemies.erase(enemy)
	enemy.queue_free()  # FIX: освобождаем узел из дерева, чтобы не копились orphan-ноды


func _build_hint_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10

	var hint := Label.new()
	hint.text = "ЗИМНИЙ БИОМ · WASD — идти · Мышь — обзор · Esc — курсор · Ctrl+R — заново"
	hint.position = Vector2(24.0, 18.0)
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	hint.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))
	hint.add_theme_constant_override("outline_size", 4)
	layer.add_child(hint)

	_stats_label = Label.new()
	_stats_label.position = Vector2(24.0, 48.0)
	_stats_label.add_theme_font_size_override("font_size", 16)
	_stats_label.add_theme_color_override("font_color", Color(0.72, 0.82, 0.95))
	_stats_label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))
	_stats_label.add_theme_constant_override("outline_size", 3)
	layer.add_child(_stats_label)

	add_child(layer)


func _process(delta: float) -> void:
	_stats_timer -= delta
	if _stats_timer > 0.0:
		return
	_stats_timer = 0.5
	if _stats_label == null:
		return
	var stats: Dictionary = _streamer.get_stats()
	_stats_label.text = "чанков: %d · объектов: %d · MultiMesh: %d · огней: %d · FPS: %d" % [
		int(stats["chunks"]), int(stats["instances"]), int(stats["mmi"]),
		int(_flicker.call("active_count")), Engine.get_frames_per_second(),
	]


## Снимок для SaveManager/автосейва: сид восстанавливает мир, прогресс
## зачистки и монеты — отдельными полями (иначе загрузка начинала уровень заново).
func get_save_data() -> Dictionary:
	return {
		"world_seed": _seed,
		"scene_path": "res://scenes/winter_biome.tscn",
		"playtime": GameFlow.playtime,
		"player_hp": _player.hp,
		"player_pos": _player.global_position,
		"coins": _coins,
		"cleared_targets": TargetManager.cleared_targets,
		"total_targets": TargetManager.total_targets,
		"world_state": {},
	}


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(
			Input.MOUSE_MODE_VISIBLE if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
			else Input.MOUSE_MODE_CAPTURED
		)
