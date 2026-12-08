extends Node3D
## ============================================================================
## ОРИЕНТИРЫ ЗОН — по одному на зону, координаты из таблицы §5 плана.
## Детерминизм: позиции фиксированы планом, детали объектов — от сида мира.
## Живут отдельно от стримера: их 6 на карту, они не должны пересоздаваться
## при смене чанков. Видимы с большого расстояния (visibility 420 м).
## ============================================================================

const MeshMerger := preload("res://scripts/world/props/mesh_merger_utils.gd")
const ForestOak := preload("res://scripts/world/props/zones/zone_forest_oak_definition.gd")
const RuinTower := preload("res://scripts/world/props/zones/zone_ruin_tower_definition.gd")
const FieldBeacon := preload("res://scripts/world/props/zones/zone_beacon_definition.gd")
const GorgeArch := preload("res://scripts/world/props/zones/zone_gorge_arch_definition.gd")
const SwampAltar := preload("res://scripts/world/props/zones/zone_swamp_altar_definition.gd")
const PerimeterObelisk := preload("res://scripts/world/props/zones/zone_perimeter_obelisk_definition.gd")

## Позиции — мировые XZ (метры от центра), как в таблице плана.
const SPOTS: Array[Dictionary] = [
	{ "script": ForestOak, "pos": Vector2(0.0, -72.0), "name": "Landmark_Oak_S1", "seed": 1101, "yaw": 0.0 },
	{ "script": RuinTower, "pos": Vector2(70.0, 5.0), "name": "Landmark_Tower_S2", "seed": 2202, "yaw": 35.0 },
	{ "script": SwampAltar, "pos": Vector2(5.0, 72.0), "name": "Landmark_Altar_S3", "seed": 3303, "yaw": 180.0 },
	{ "script": FieldBeacon, "pos": Vector2(-70.0, -5.0), "name": "Landmark_Beacon_S4", "seed": 4404, "yaw": 90.0 },
	{ "script": GorgeArch, "pos": Vector2(-65.0, -65.0), "name": "Landmark_Arch_S5", "seed": 5505, "yaw": -60.0 },
	{ "script": PerimeterObelisk, "pos": Vector2(85.0, -85.0), "name": "Landmark_Obelisk_P", "seed": 6606, "yaw": 15.0 },
]

const VIEW_END := 420.0


## Построить все ориентиры. terrain нужен для посадки на высоту рельефа.
func build(world_seed: int, terrain: Node3D) -> void:
	# Имя обязательно: без него Godot нумерует узел глобальным счётчиком
	# (@Node3D@N), и подпись дерева перестаёт быть воспроизводимой.
	if name.is_empty() or name.begins_with("@"):
		name = "ZoneLandmarks"
	for spot in SPOTS:
		var generator: Node3D = spot["script"].new()
		generator.name = spot["name"]
		# Дуб-ориентир — единственный с коллизией (план: 1 capsule).
		if generator.get("collision") != null:
			generator.set("collision", true)
		generator.setup(int(spot["seed"]) ^ world_seed)
		generator.build()
		var pos: Vector2 = spot["pos"]
		generator.position = Vector3(pos.x, terrain.height_at(pos.x, pos.y), pos.y)
		# Поворот фиксирован планом: ориентир должен смотреть «в карту».
		generator.rotation.y = deg_to_rad(float(spot["yaw"]))
		# Склейка по материалу: башня 3 → 3 поверхности (STONE/SNOW/окно),
		# но узлов и draw call уже меньше, чем частей.
		MeshMerger.merge_children(generator)
		for mi in generator.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visibility_range_end = VIEW_END
			(mi as MeshInstance3D).visibility_range_end_margin = 40.0
		add_child(generator)
