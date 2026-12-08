extends Node3D
## ============================================================================
## ПРЕВЬЮ ГЕНЕРАТОРОВ ПРОПСОВ (часть 1 из 3).
## Ряд объектов на реальном рельефе WinterTerrain + орбитальная камера.
## Освещение здесь временное (луна + ambient), чтобы объекты было видно;
## полноценная система освещения — часть 3.
## Запуск: godot --path . res://scenes/dev/props_preview.tscn
## ============================================================================

const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")
const TreeGenerator := preload("res://scripts/world/props/structure_tree_generator.gd")
const HouseGenerator := preload("res://scripts/world/props/structure_house_generator.gd")
const RockGenerator := preload("res://scripts/world/props/structure_rock_generator.gd")
const CrateGenerator := preload("res://scripts/world/props/structure_crate_generator.gd")
const CampfireGenerator := preload("res://scripts/world/props/campfire_generator.gd")

const ORBIT_RADIUS: float = 11.5
const ORBIT_HEIGHT: float = 4.0
const ORBIT_SPEED: float = 0.12

var _terrain: Node3D
var _camera: Camera3D
var _orbit_angle: float = 0.7
var _look_target := Vector3(0.8, 1.1, 0.0)


func _ready() -> void:
	_terrain = WinterTerrain.new()
	_terrain.name = "Terrain"
	add_child(_terrain)
	_terrain.generate(20260101)

	_build_environment()
	_spawn_props()
	_build_camera()


func _build_environment() -> void:
	var env_node := WorldEnvironment.new()
	env_node.name = "PreviewEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.42, 0.55)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_node.environment = env
	add_child(env_node)

	var moon := DirectionalLight3D.new()
	moon.name = "PreviewMoon"
	moon.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	moon.light_color = Color(0.8, 0.87, 1.0)
	moon.light_energy = 1.2
	moon.shadow_enabled = true
	add_child(moon)


## Ряд: три ели, дом, два камня, ящик, бочка, костёр.
func _spawn_props() -> void:
	var defs: Array = [
		{ "script": TreeGenerator, "seed": 101, "x": -8.0 },
		{ "script": TreeGenerator, "seed": 102, "x": -5.4 },
		{ "script": TreeGenerator, "seed": 103, "x": -2.8 },
		{ "script": HouseGenerator, "seed": 201, "x": 0.6 },
		{ "script": RockGenerator, "seed": 301, "x": 3.4 },
		{ "script": RockGenerator, "seed": 302, "x": 4.9, "large": true },
		{ "script": CrateGenerator, "seed": 401, "x": 6.4 },
		{ "script": CrateGenerator, "seed": 402, "x": 8.0, "variant": &"barrel" },
		{ "script": CampfireGenerator, "seed": 501, "x": 10.2 },
	]
	for def: Dictionary in defs:
		var gen: Node3D = def["script"].new()
		gen.setup(int(def["seed"]))
		if def.get("large", false):
			gen.set("use_large", true)
		if def.has("variant"):
			gen.set("variant", def["variant"])
		gen.build()
		var x: float = float(def["x"])
		gen.position = Vector3(x, _terrain.height_at(x, 0.0), 0.0)
		add_child(gen)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "PreviewCamera"
	_camera.fov = 60.0
	_camera.current = true
	add_child(_camera)
	_update_camera()


func _process(delta: float) -> void:
	_orbit_angle += delta * ORBIT_SPEED
	_update_camera()


func _update_camera() -> void:
	if _camera == null:
		return
	_camera.position = _look_target + Vector3(
		cos(_orbit_angle) * ORBIT_RADIUS,
		ORBIT_HEIGHT,
		sin(_orbit_angle) * ORBIT_RADIUS
	)
	_camera.look_at(_look_target, Vector3.UP)
