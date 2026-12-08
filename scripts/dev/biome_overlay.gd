extends Node3D
## ============================================================================
## DEBUG-ОВЕРЛЕЙ БИОМОВ (временный, задача 4 части 1).
## Цветные плоскости по чанкам: цвет — зона, к границе цвет подмешивается к
## соседу, зазор 2 м показывает сетку чанков. Сверху — легенда зон.
##
## Запуск (окно, не headless):
##   godot --path . res://scenes/dev/biome_overlay.tscn
##   godot --path . res://scenes/dev/biome_overlay.tscn -- --world-seed=777
##
## Scene удаляется после приёмки раскладки — геймплей её не грузит.
## ============================================================================

const BiomeMap := preload("res://scripts/world/biome_definition_map.gd")
const WinterTerrain := preload("res://scripts/world/terrain_winter_layout.gd")

const CHUNK_SIZE: float = 56.0
const WORLD_SIZE: float = 500.0
const CHUNKS_PER_AXIS: int = 9          # 9×9 чанков = весь мир 500 м
const QUAD_GAP: float = 2.0             # зазор между плоскостями, м
const OVERLAY_Y: float = 4.0            # выше рельефа, ниже верхушек елей

@export var world_seed: int = 777

var _biome = BiomeMap.new()


func _ready() -> void:
	var seed_arg: int = _cmdline_seed()
	if seed_arg > 0:
		world_seed = seed_arg
	_biome.setup(world_seed)
	_add_environment()
	_add_terrain()
	_add_camera()
	_add_zone_quads()
	_add_legend()
	print("[biome-overlay] сид %d, %d×%d чанков, зон: %d" % [
		world_seed, CHUNKS_PER_AXIS, CHUNKS_PER_AXIS, BiomeMap.ZONE_NAMES.size()])


func _cmdline_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world-seed="):
			return maxi(int(arg.trim_prefix("--world-seed=")), 0)
	return 0


func _add_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.09, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.75)
	env.ambient_light_energy = 0.75
	var world_env := WorldEnvironment.new()
	world_env.name = "OverlayEnv"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "OverlaySun"
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.05
	add_child(sun)


func _add_terrain() -> void:
	var terrain := WinterTerrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.generate(world_seed)


func _add_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "TopView"
	# Высота 430 м при FOV 70° покрывает 9×9 чанков (504 м) целиком.
	camera.position = Vector3(0.0, 430.0, 1.0)
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	camera.fov = 70.0
	camera.current = true
	add_child(camera)


func _add_zone_quads() -> void:
	var quad_size: float = CHUNK_SIZE - QUAD_GAP
	var half: float = WORLD_SIZE * 0.5
	var mesh := QuadMesh.new()
	mesh.size = Vector2(quad_size, quad_size)

	for cx in CHUNKS_PER_AXIS:
		for cz in CHUNKS_PER_AXIS:
			var center := Vector2(
				(cx + 0.5) * CHUNK_SIZE - half,
				(cz + 0.5) * CHUNK_SIZE - half
			)
			var sample: Dictionary = _biome.sample(center.x, center.y)
			var zone: int = int(sample["zone"])
			var color: Color = _biome.zone_color(zone)
			var blend: int = int(sample["blend"])
			var t: float = float(sample["t"])
			if blend >= 0 and t > 0.0:
				color = color.lerp(_biome.zone_color(blend), t * 0.7)
			# К центру зоны — плотнее цвет, к границе — прозрачнее.
			color.a = 0.72 - 0.32 * t

			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color = color
			material.no_depth_test = true       # оверлей виден поверх рельефа
			material.render_priority = 1

			var mi := MeshInstance3D.new()
			mi.name = "Zone_%d_%d_%s" % [cx, cz, _biome.zone_name(zone)]
			mi.mesh = mesh
			mi.material_override = material
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(center.x, OVERLAY_Y, center.y)
			mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			add_child(mi)


func _add_legend() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Legend"
	add_child(layer)

	var text := "[font_size=18][b]BIOMES[/b]  seed=%d[/font_size]\n" % world_seed
	for i in BiomeMap.ZONE_NAMES.size():
		var color: Color = BiomeMap.ZONE_COLORS[i]
		text += "[color=#%s]■[/color] %s\n" % [color.to_html(false), BiomeMap.ZONE_NAMES[i]]
	text += "\n[color=#9aa4b2]±30 — ядро, ±75 — периметр[/color]"

	var label := RichTextLabel.new()
	label.name = "LegendText"
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.position = Vector2(14.0, 14.0)
	label.size = Vector2(300.0, 380.0)
	label.text = text
	layer.add_child(label)
