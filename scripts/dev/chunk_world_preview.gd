extends Node3D
## ============================================================================
## ПРЕВЬЮ ЧАНКОВОГО МИРА (часть 2+3): рельеф, игрок, потоковые чанки,
## зимняя ночь (свет/туман/виньетка) и снегопад.
## Запуск: godot --path . res://scenes/dev/chunk_world_preview.tscn
## ============================================================================

const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const WinterEnvironment := preload("res://scripts/world/environment_winter_setup.gd")
const ChunkStreamer := preload("res://scripts/world/level_chunk_streamer.gd")
const Snowfall := preload("res://scripts/world/environment_snowfall.gd")
const FireFlicker := preload("res://scripts/world/environment_fire_flicker.gd")

const WORLD_SEED: int = 777001
const VIEW_DISTANCE: float = 168.0

var _terrain: Node3D
var _player: AdvancedPlayerController
var _streamer: Node3D
var _flicker: Node3D
var _stats_label: Label
var _stats_timer: float = 0.0


func _ready() -> void:
	_terrain = WinterTerrain.new()
	_terrain.name = "Terrain"
	add_child(_terrain)
	_terrain.generate(WORLD_SEED)

	var profile: Dictionary = SettingsManager.get_quality_profile()
	var view_distance: float = float(profile.get("view_distance", VIEW_DISTANCE))
	WinterEnvironment.new().configure(self, view_distance, profile)

	_player = AdvancedPlayerController.new()
	_player.name = "Player"
	_player.position = Vector3(0.0, _terrain.height_at(0.0, 0.0) + 0.6, 0.0)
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
	_streamer.setup(_terrain, _player, WORLD_SEED)

	var snow: GPUParticles3D = Snowfall.new()
	snow.name = "Snowfall"
	add_child(snow)
	snow.amount = int(profile.get("snow", 900))
	snow.attach_to(_player)

	_build_hint_ui()
	GameStateManager.change_state(GameStateManager.GameState.GAMEPLAY)


func _build_hint_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10

	var hint := Label.new()
	hint.text = "ЧАНКОВЫЙ МИР 500×500 · WASD — идти · Мышь — обзор · Ctrl+R — заново"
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
