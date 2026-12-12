extends RefCounted
class_name FieldWorldData

## ============================================================================
# FieldWorldData — Модель рельефа, тропинки, водоёма и пространственных зон
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Отвечает за высотную сетку,
## маску тропы, влажность, определение зон и типов поверхности.
## Зависимости: FieldEnums, FieldMath.
## ============================================================================

var seed_val: int = 20261209
var size: float = 160.0
var half_size: float = 80.0
var subdivisions: int = 128
var max_height: float = 14.0
var water_level: float = -1.35

var pond_center: Vector2 = Vector2(-24.0, 18.0)
var pond_radius: Vector2 = Vector2(20.0, 14.5)
var test_arena_center: Vector2 = Vector2(26.0, -18.0)
var test_arena_radius: float = 14.0
var ridge_center: Vector2 = Vector2(-38.0, -34.0)
var wind_corridor_start: Vector2 = Vector2(-10.0, -45.0)
var wind_corridor_end: Vector2 = Vector2(40.0, 32.0)

var path_points: PackedVector2Array = PackedVector2Array()
var height_grid: PackedFloat32Array = PackedFloat32Array()
var path_mask_grid: PackedFloat32Array = PackedFloat32Array()
var moisture_grid: PackedFloat32Array = PackedFloat32Array()

func _init(p_seed: int, p_size: float, p_subdivs: int, p_max_h: float, p_water_lvl: float) -> void:
	seed_val = p_seed
	size = p_size
	half_size = p_size * 0.5
	subdivisions = p_subdivs
	max_height = p_max_h
	water_level = p_water_lvl
	_build_path_spline()
	_bake_grids()


func _build_path_spline() -> void:
	path_points.clear()
	var raw_pts: Array[Vector2] = [
		Vector2(-58.0, 48.0),
		Vector2(-38.0, 34.0),
		Vector2(-18.0, 26.0),
		Vector2(-4.0, 12.0),
		Vector2(6.0, 0.0),
		Vector2(16.0, -10.0),
		Vector2(26.0, -18.0),
		Vector2(44.0, -28.0),
		Vector2(60.0, -44.0),
	]
	for i in range(raw_pts.size() - 1):
		var p0: Vector2 = raw_pts[maxi(0, i - 1)]
		var p1: Vector2 = raw_pts[i]
		var p2: Vector2 = raw_pts[i + 1]
		var p3: Vector2 = raw_pts[mini(raw_pts.size() - 1, i + 2)]
		var steps: int = 8
		for s in range(steps):
			var t: float = float(s) / float(steps)
			path_points.append(_catmull_rom(p0, p1, p2, p3, t))
	path_points.append(raw_pts[raw_pts.size() - 1])


func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func compute_path_distance(pos2d: Vector2) -> float:
	var best: float = 99999.0
	for i in range(path_points.size() - 1):
		var d: float = FieldMath.dist_to_segment_2d(pos2d, path_points[i], path_points[i + 1])
		if d < best:
			best = d
	return best


func compute_analytical_height(x: float, z: float) -> float:
	var p: Vector2 = Vector2(x, z)
	var macro: float = FieldMath.fbm_2d(x * 0.015, z * 0.015, seed_val, 4) * (max_height * 0.42)
	var medium: float = FieldMath.fbm_2d(x * 0.045, z * 0.045, seed_val + 77, 3) * 1.45
	var micro: float = FieldMath.fbm_2d(x * 0.14, z * 0.14, seed_val + 311, 2) * 0.22
	var h: float = macro + medium + micro + 1.2

	var d_ridge: float = p.distance_to(ridge_center)
	var ridge_mask: float = 1.0 - FieldMath.smootherstep(8.0, 38.0, d_ridge)
	var ridge_detail: float = FieldMath.ridged_fbm_2d(x * 0.045, z * 0.045, seed_val + 505, 4)
	h += ridge_mask * (4.0 + ridge_detail * (max_height * 0.68))

	var rel_pond: Vector2 = Vector2((x - pond_center.x) / pond_radius.x, (z - pond_center.y) / pond_radius.y)
	var pond_dist: float = rel_pond.length()
	var pond_warp: float = FieldMath.fbm_2d(x * 0.08, z * 0.08, seed_val + 909, 2) * 0.14
	var pond_t: float = 1.0 - FieldMath.smootherstep(0.45, 1.35, pond_dist + pond_warp)
	h = lerpf(h, water_level - 2.35, pond_t)

	var d_arena: float = p.distance_to(test_arena_center)
	var arena_mask: float = 1.0 - FieldMath.smootherstep(6.0, 14.0, d_arena)
	h = lerpf(h, water_level - 0.5, arena_mask * 0.6)

	return clampf(h, water_level - 3.0, max_height)


func _bake_grids() -> void:
	var stride: int = subdivisions + 1
	height_grid.resize(stride * stride)
	path_mask_grid.resize(stride * stride)
	moisture_grid.resize(stride * stride)

	for iz in range(stride):
		for ix in range(stride):
			var x: float = -half_size + float(ix) / float(subdivisions) * size
			var z: float = -half_size + float(iz) / float(subdivisions) * size
			var h: float = compute_analytical_height(x, z)
			height_grid[iz * stride + ix] = h
			path_mask_grid[iz * stride + ix] = clampf(1.0 - compute_path_distance(Vector2(x, z)) * 0.15, 0.0, 1.0)
			moisture_grid[iz * stride + ix] = clampf(0.3 + FieldMath.value_noise_2d(x * 0.05, z * 0.05, seed_val) * 0.4, 0.0, 1.0)


func get_height_at(x: float, z: float) -> float:
	var fx: float = clampf((x + half_size) / size * float(subdivisions), 0.0, float(subdivisions) - 0.001)
	var fz: float = clampf((z + half_size) / size * float(subdivisions), 0.0, float(subdivisions) - 0.001)
	var ix: int = int(floor(fx))
	var iz: int = int(floor(fz))
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var stride: int = subdivisions + 1
	var h00: float = height_grid[iz * stride + ix]
	var h10: float = height_grid[iz * stride + ix + 1]
	var h01: float = height_grid[(iz + 1) * stride + ix]
	var h11: float = height_grid[(iz + 1) * stride + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func get_normal_at(x: float, z: float) -> Vector3:
	var eps: float = 0.5
	var hl: float = get_height_at(x - eps, z)
	var hr: float = get_height_at(x + eps, z)
	var hd: float = get_height_at(x, z - eps)
	var hu: float = get_height_at(x, z + eps)
	return Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()


func get_path_mask_at(x: float, z: float) -> float:
	var fx: float = clampf((x + half_size) / size * float(subdivisions), 0.0, float(subdivisions) - 0.001)
	var fz: float = clampf((z + half_size) / size * float(subdivisions), 0.0, float(subdivisions) - 0.001)
	var ix: int = int(floor(fx))
	var iz: int = int(floor(fz))
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var stride: int = subdivisions + 1
	var m00: float = path_mask_grid[iz * stride + ix]
	var m10: float = path_mask_grid[iz * stride + ix + 1]
	var m01: float = path_mask_grid[(iz + 1) * stride + ix]
	var m11: float = path_mask_grid[(iz + 1) * stride + ix + 1]
	return lerpf(lerpf(m00, m10, tx), lerpf(m01, m11, tx), tz)


func get_moisture_at(x: float, z: float) -> float:
	var fx: float = clampf((x + half_size) / size * float(subdivisions), 0.0, float(subdivisions) - 0.001)
	var fz: float = clampf((z + half_size) / size * float(subdivisions), 0.0, float(subdivisions) - 0.001)
	var ix: int = int(floor(fx))
	var iz: int = int(floor(fz))
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var stride: int = subdivisions + 1
	var m00: float = moisture_grid[iz * stride + ix]
	var m10: float = moisture_grid[iz * stride + ix + 1]
	var m01: float = moisture_grid[(iz + 1) * stride + ix]
	var m11: float = moisture_grid[(iz + 1) * stride + ix + 1]
	return lerpf(lerpf(m00, m10, tx), lerpf(m01, m11, tx), tz)


func get_zone_at(pos: Vector3) -> int:
	var p: Vector2 = Vector2(pos.x, pos.z)
	if p.distance_to(test_arena_center) <= test_arena_radius + 1.5:
		return FieldEnums.ZoneType.TEST_ARENA
	var rel_pond: Vector2 = Vector2((p.x - pond_center.x) / pond_radius.x, (p.y - pond_center.y) / pond_radius.y)
	if rel_pond.length() <= 1.35:
		return FieldEnums.ZoneType.POND_SHORE
	if p.distance_to(ridge_center) <= 26.0:
		return FieldEnums.ZoneType.ROCKY_RIDGE
	if get_path_mask_at(p.x, p.y) > 0.45:
		return FieldEnums.ZoneType.DIRT_PATH
	if FieldMath.dist_to_segment_2d(p, wind_corridor_start, wind_corridor_end) < 9.0:
		return FieldEnums.ZoneType.WIND_CORRIDOR
	return FieldEnums.ZoneType.CENTRAL_MEADOW


func get_surface_at(pos: Vector3) -> int:
	var h: float = get_height_at(pos.x, pos.z)
	if h < water_level + 0.12:
		return FieldEnums.SurfaceMaterialType.SHALLOW_WATER
	var p2d: Vector2 = Vector2(pos.x, pos.z)
	if p2d.distance_to(test_arena_center) <= test_arena_radius * 0.82:
		return FieldEnums.SurfaceMaterialType.TEST_PAD
	if get_path_mask_at(pos.x, pos.z) > 0.5:
		return FieldEnums.SurfaceMaterialType.DIRT
	var n: Vector3 = get_normal_at(pos.x, pos.z)
	if n.y < 0.78 or h > max_height * 0.48:
		return FieldEnums.SurfaceMaterialType.ROCK
	return FieldEnums.SurfaceMaterialType.GRASS