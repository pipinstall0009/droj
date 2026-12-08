extends Node
## ============================================================================
## ZONE SPAWNER — раскладка 12 целей-врагов по зонам единого мира.
## Цели в «Дрожи» — это убитые враги (TargetManager считает смерти), поэтому
## «12 целей» = 12 врагов: деревня 2, лес 1, руины 3, болото 2, поля 2, ущелье 2.
##
## Детерминизм: точки выводятся из сида мира; зона каждой точки проверяется
## через BiomeMap — враг не должен стоять в чужой зоне из-за шумовой границы.
##
## Плотность по зоне (для будущих подкреплений, часть 3): руины плотнее,
## поля реже, в углах и на периметре боевых спавнов нет.
## ============================================================================

const BiomeMap := preload("res://scripts/world/biome_definition_map.gd")

## Минимальное расстояние от спавна игрока — как у старого кольца (9.5 м),
## оставляем запас 9 м, чтобы игрок не рождался в враге.
const MIN_DISTANCE_FROM_CENTER: float = 9.0
## Максимальный перепад высоты в радиусе 2 м: на крутых склонах ущелья
## капсула врага рождается внутри стены и проваливается.
const MAX_LOCAL_SLOPE: float = 2.2

## План: зона, сколько врагов, центр притяжения (XZ) и разброс.
const PLAN: Array[Dictionary] = [
	{ "zone": BiomeMap.Zone.VILLAGE, "count": 2, "center": Vector2(0.0, 0.0), "spread": 12.0 },
	{ "zone": BiomeMap.Zone.FOREST, "count": 1, "center": Vector2(0.0, -52.0), "spread": 10.0 },
	{ "zone": BiomeMap.Zone.RUINS, "count": 3, "center": Vector2(56.0, 2.0), "spread": 12.0 },
	{ "zone": BiomeMap.Zone.SWAMP, "count": 2, "center": Vector2(4.0, 54.0), "spread": 10.0 },
	{ "zone": BiomeMap.Zone.FIELDS, "count": 2, "center": Vector2(-56.0, -4.0), "spread": 12.0 },
	{ "zone": BiomeMap.Zone.GORGE, "count": 2, "center": Vector2(-54.0, -54.0), "spread": 10.0 },
]

## Модификатор плотности боевых спавнов по зоне (план: руины плотнее, поля реже).
const DENSITY: Dictionary = {
	BiomeMap.Zone.VILLAGE: 0.2,
	BiomeMap.Zone.FOREST: 1.0,
	BiomeMap.Zone.RUINS: 1.4,
	BiomeMap.Zone.SWAMP: 0.9,
	BiomeMap.Zone.FIELDS: 0.6,
	BiomeMap.Zone.GORGE: 1.2,
	BiomeMap.Zone.CORNER_NE: 0.5,
	BiomeMap.Zone.CORNER_SE: 0.5,
	BiomeMap.Zone.CORNER_SW: 0.5,
	BiomeMap.Zone.PERIMETER: 0.0,
}


func total_enemies() -> int:
	var total: int = 0
	for entry in PLAN:
		total += int(entry["count"])
	return total


func density_factor(zone: int) -> float:
	return float(DENSITY.get(zone, 0.5))


## Точки спавна врагов: детерминированно от сида мира, по одной зоне на точку.
func build_points(world_seed: int, terrain: Node3D, biome: BiomeMap) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 7919 + 17

	var points: Array[Vector3] = []
	for entry in PLAN:
		var zone: int = int(entry["zone"])
		var center: Vector2 = entry["center"]
		var spread: float = float(entry["spread"])
		var placed: int = 0
		var attempts: int = 0
		while placed < int(entry["count"]) and attempts < 60:
			attempts += 1
			var angle: float = rng.randf() * TAU
			var radius: float = spread * rng.randf_range(0.25, 1.0)
			var x: float = center.x + cos(angle) * radius
			var z: float = center.y + sin(angle) * radius
			# Зона точки обязана совпасть с планом: шумовые границы не должны
			# ставить «лесного» врага в руины.
			if biome.biome_at(x, z) != zone:
				continue
			if Vector2(x, z).length() < MIN_DISTANCE_FROM_CENTER:
				continue
			var height: float = terrain.height_at(x, z)
			# В ущелье ставим только на днище: любой склон там — стена траншеи.
			var max_relief: float = 0.8 if zone == BiomeMap.Zone.GORGE else MAX_LOCAL_SLOPE
			if _local_relief(terrain, x, z) > max_relief:
				continue
			points.append(Vector3(x, height + 0.4, z))
			placed += 1
	return points


## Перепад высот вокруг точки (2 м): отсекает крутые стены ущелья и обрывы.
func _local_relief(terrain: Node3D, x: float, z: float) -> float:
	var min_h: float = INF
	var max_h: float = -INF
	for offset in [Vector2(2.0, 0.0), Vector2(-2.0, 0.0), Vector2(0.0, 2.0), Vector2(0.0, -2.0), Vector2.ZERO]:
		var h: float = terrain.height_at(x + offset.x, z + offset.y)
		min_h = minf(min_h, h)
		max_h = maxf(max_h, h)
	return max_h - min_h
