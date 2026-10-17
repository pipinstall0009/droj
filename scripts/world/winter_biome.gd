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

const WinterTerrain := preload("res://scripts/world/winter_terrain.gd")
const WinterEnvironment := preload("res://scripts/world/winter_environment.gd")
const ChunkStreamer := preload("res://scripts/world/chunk_streamer.gd")
const Snowfall := preload("res://scripts/world/snowfall.gd")
const FireFlicker := preload("res://scripts/world/fire_flicker.gd")
const BiomeMap := preload("res://scripts/world/biome_map.gd")
const ZoneLandmarks := preload("res://scripts/world/zone_landmarks.gd")

const WORLD_SIZE: float = 500.0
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
var _player: AdvancedPlayerController = null
var _streamer: Node3D = null
var _snow: GPUParticles3D = null
var _flicker: Node3D = null
var _stats_label: Label = null
var _stats_timer: float = 0.0


func _ready() -> void:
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
		EventBus.player_hp_changed.emit(_player.hp, _player.MAX_HP)

	_snow = Snowfall.new()
	_snow.name = "Snowfall"
	add_child(_snow)
	_snow.amount = int(profile.get("snow", 900))
	_snow.attach_to(_player)

	_build_hint_ui()
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)


## Сид мира: --world-seed=N в аргументах после "--", иначе @export world_seed.
func _resolve_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world-seed="):
			return maxi(int(arg.trim_prefix("--world-seed=")), 0)
	return world_seed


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
	var stats: Dictionary = _streamer.get_stats()
	_stats_label.text = "чанков: %d · объектов: %d · MultiMesh: %d · огней: %d · FPS: %d" % [
		int(stats["chunks"]), int(stats["instances"]), int(stats["mmi"]),
		int(_flicker.call("active_count")), Engine.get_frames_per_second(),
	]


## Снимок для SaveManager/автосейва: сид полностью восстанавливает мир.
func get_save_data() -> Dictionary:
	return {
		"world_seed": _seed,
		"scene_path": "res://scenes/winter_biome.tscn",
		"playtime": GameFlow.playtime,
		"player_hp": _player.hp,
		"player_pos": _player.global_position,
		"coins": 0,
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
