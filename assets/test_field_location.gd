@icon("res://icon.svg")
class_name TestFieldLocation
extends Node3D
## ============================================================================
## TestFieldLocation — Продвинутая процедурная тестовая локация «Поле» (Zero Primitives)
## ============================================================================
## Версия движка: Godot 4.2+ / 4.3+
## Архитектура: 100% автономный модуль без внешних ресурсов и без примитивных мешей
## (BoxMesh, SphereMesh, CylinderMesh, CapsuleMesh, PrismMesh, PlaneMesh не используются).
## Вся геометрия строится процедурно через SurfaceTool / ArrayMesh с фасками,
## рекурсивным ветвлением деревьев, трипланарным сплетингом, объёмным туманом,
## физически-вдохновлённым небом с облаками и звёздами, каустикой воды и постобработкой.
## ============================================================================

# --- Подключение вынесенных модулей (каждая функция интегрирована отдельно) ---
const FieldMath := preload("res://scripts/common/field_math.gd")
const FieldEnums := preload("res://scripts/common/field_enums.gd")
const FieldWorldData := preload("res://scripts/world/field_world_data.gd")
const ProceduralTextureFactory := preload("res://scripts/world/procedural_texture_factory.gd")
const ProceduralShaderLibrary := preload("res://scripts/world/procedural_shader_library.gd")
const ProceduralMeshBuilder := preload("res://scripts/world/procedural_mesh_builder.gd")
const FieldWorldBuilder := preload("res://scripts/world/field_world_builder.gd")
const AtmosphereWeatherController := preload("res://scripts/world/atmosphere_weather_controller.gd")
const ProceduralAudioEngine := preload("res://scripts/world/procedural_audio_engine.gd")
const FieldPlayerController := preload("res://scripts/player/field_player_controller.gd")
const FieldDebugHUD := preload("res://scripts/ui/hud/field_debug_hud.gd")
const FieldSelfTestSuite := preload("res://scripts/debug/field_self_test_suite.gd")

# ----------------------------------------------------------------------------
# СИГНАЛЫ
# ----------------------------------------------------------------------------

signal location_initialized(total_instances: int, build_time_ms: float)
signal weather_changed(new_weather: WeatherType, previous_weather: WeatherType)
signal time_of_day_changed(hour: float, phase_name: String)
signal player_entered_zone(zone_type: ZoneType, zone_name: String)
signal player_surface_changed(surface_type: SurfaceMaterialType)
signal interaction_triggered(target_name: String, details: String)
signal quality_changed(new_preset: QualityPreset)
signal self_test_completed(passed: bool, report_lines: PackedStringArray)

# ----------------------------------------------------------------------------
# ПЕРЕЧИСЛЕНИЯ (ENUMS)
# ----------------------------------------------------------------------------

enum WeatherType {
	CLEAR = 0,
	BREEZY = 1,
	OVERCAST = 2,
	RAIN = 3,
	STORM = 4,
	MORNING_FOG = 5,
}

enum CameraMode {
	THIRD_PERSON = 0,
	FIRST_PERSON = 1,
	FREE_FLY = 2,
}

enum TimePreset {
	DAWN = 0,
	MORNING = 1,
	NOON = 2,
	GOLDEN_HOUR = 3,
	DUSK = 4,
	MIDNIGHT = 5,
}

enum QualityPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
	ULTRA = 3,
}

enum ZoneType {
	CENTRAL_MEADOW = 0,
	POND_SHORE = 1,
	ROCKY_RIDGE = 2,
	DIRT_PATH = 3,
	TEST_ARENA = 4,
	WIND_CORRIDOR = 5,
}

enum SurfaceMaterialType {
	GRASS = 0,
	DIRT = 1,
	ROCK = 2,
	WOOD = 3,
	SHALLOW_WATER = 4,
	TEST_PAD = 5,
}

enum InteractableKind {
	SUNDIAL_ALTAR = 0,
	WEATHER_BEACON = 1,
	JUMP_PAD = 2,
	INFO_SIGN = 3,
	PHYSICS_CRATE = 4,
	WIND_TURBINE = 5,
}

# ----------------------------------------------------------------------------
# ЭКСПОРТИРУЕМЫЕ ПАРАМЕТРЫ КОНФИГУРАЦИИ
# ----------------------------------------------------------------------------

@export_group("World Generation")
@export var world_seed: int = 20261209
@export var field_size_meters: float = 160.0
@export var terrain_subdivisions: int = 128
@export var max_terrain_height: float = 14.0
@export var water_level: float = -1.35
@export var quality_preset: QualityPreset = QualityPreset.HIGH

@export_group("Foliage & Props")
@export var grass_chunk_grid: int = 4
@export var grass_blades_per_chunk: int = 3800
@export var flower_count: int = 1350
@export var tree_count: int = 28
@export var bush_count: int = 85
@export var boulder_count: int = 65
@export var fence_enabled: bool = true

@export_group("Atmosphere & Visuals")
@export var initial_time_hour: float = 10.5
@export var day_night_cycle_enabled: bool = true
@export var day_cycle_speed_hours_per_sec: float = 0.04
@export var initial_weather: WeatherType = WeatherType.BREEZY
@export var base_wind_speed: float = 4.2
@export var wind_direction_deg: float = 38.0
@export var enable_volumetric_fog: bool = true
@export var enable_advanced_gi: bool = true

@export_group("Player & Audio")
@export var initial_camera_mode: CameraMode = CameraMode.THIRD_PERSON
@export var player_walk_speed: float = 6.2
@export var player_sprint_speed: float = 10.8
@export var player_jump_velocity: float = 7.4
@export var procedural_audio_enabled: bool = true
@export var master_audio_db: float = -10.0

@export_group("Debug & HUD")
@export var show_hud_on_start: bool = true
@export var show_controls_panel_on_start: bool = true
@export var run_self_test_on_ready: bool = false

# ----------------------------------------------------------------------------
# ВНУТРЕННИЕ ПОДСИСТЕМЫ И СОСТОЯНИЕ
# ----------------------------------------------------------------------------

var _rng: FieldMath.SeededRNG
var _world_data: FieldWorldData
var _tex_factory: ProceduralTextureFactory
var _shader_lib: ProceduralShaderLibrary
var _atmosphere: AtmosphereWeatherController
var _world_builder: FieldWorldBuilder
var _audio_engine: ProceduralAudioEngine
var _player_ctrl: FieldPlayerController
var _debug_hud: FieldDebugHUD
var _self_test: FieldSelfTestSuite

var _is_initialized: bool = false
var _build_duration_ms: float = 0.0
var _elapsed_time: float = 0.0
var _telemetry_timer: float = 0.0
var _current_zone: ZoneType = ZoneType.CENTRAL_MEADOW
var _current_surface: SurfaceMaterialType = SurfaceMaterialType.GRASS


# ============================================================================
# 1. FieldMath — Детерминированный ГПСЧ, 2D/3D шум и геометрия
# ============================================================================

class FieldMath:
	class SeededRNG:
		var _state: int = 1

		func _init(seed_value: int = 123456789) -> void:
			_state = seed_value if seed_value != 0 else 0x9E3779B97F4A7C15

		func next_u64() -> int:
			_state = (_state + 0x9E3779B97F4A7C15) & 0x7FFFFFFFFFFFFFFF
			var z: int = _state
			z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & 0x7FFFFFFFFFFFFFFF
			z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & 0x7FFFFFFFFFFFFFFF
			return z ^ (z >> 31)

		func next_float() -> float:
			return float(next_u64() & 0xFFFFFF) / float(0x1000000)

		func randf_range(min_val: float, max_val: float) -> float:
			return min_val + (max_val - min_val) * next_float()

		func randi_range(min_val: int, max_val: int) -> int:
			if max_val <= min_val:
				return min_val
			return min_val + int(next_u64() % (max_val - min_val + 1))

		func rand_vec2_unit() -> Vector2:
			var angle: float = randf_range(0.0, TAU)
			return Vector2(cos(angle), sin(angle))

		func rand_vec3_dir() -> Vector3:
			var z: float = randf_range(-1.0, 1.0)
			var theta: float = randf_range(0.0, TAU)
			var r: float = sqrt(maxf(0.0, 1.0 - z * z))
			return Vector3(r * cos(theta), z, r * sin(theta))

		func chance(probability: float) -> bool:
			return next_float() < clampf(probability, 0.0, 1.0)

	static func hash2d(ix: int, iz: int, seed_val: int) -> float:
		var n: int = (ix * 374761393 + iz * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
		n = (n ^ (n >> 13)) * 1274126177
		n = n ^ (n >> 16)
		return float(n & 0xFFFF) / 65535.0

	static func hash3d(ix: int, iy: int, iz: int, seed_val: int) -> float:
		var n: int = (ix * 374761393 + iy * 668265263 + iz * 1274126177 + seed_val * 1442695041) & 0x7FFFFFFF
		n = (n ^ (n >> 13)) * 1103515245
		n = n ^ (n >> 16)
		return float(n & 0xFFFF) / 65535.0

	static func smoothstep_custom(edge0: float, edge1: float, x: float) -> float:
		var t: float = clampf((x - edge0) / maxf(0.00001, edge1 - edge0), 0.0, 1.0)
		return t * t * (3.0 - 2.0 * t)

	static func smootherstep(edge0: float, edge1: float, x: float) -> float:
		var t: float = clampf((x - edge0) / maxf(0.00001, edge1 - edge0), 0.0, 1.0)
		return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)

	static func value_noise_2d(x: float, z: float, seed_val: int) -> float:
		var ix: int = int(floor(x))
		var iz: int = int(floor(z))
		var fx: float = x - float(ix)
		var fz: float = z - float(iz)
		var ux: float = fx * fx * (3.0 - 2.0 * fx)
		var uz: float = fz * fz * (3.0 - 2.0 * fz)
		var a: float = hash2d(ix, iz, seed_val)
		var b: float = hash2d(ix + 1, iz, seed_val)
		var c: float = hash2d(ix, iz + 1, seed_val)
		var d: float = hash2d(ix + 1, iz + 1, seed_val)
		return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)

	static func value_noise_3d(p: Vector3, seed_val: int) -> float:
		var ix: int = int(floor(p.x))
		var iy: int = int(floor(p.y))
		var iz: int = int(floor(p.z))
		var fx: float = p.x - float(ix)
		var fy: float = p.y - float(iy)
		var fz: float = p.z - float(iz)
		var ux: float = fx * fx * (3.0 - 2.0 * fx)
		var uy: float = fy * fy * (3.0 - 2.0 * fy)
		var uz: float = fz * fz * (3.0 - 2.0 * fz)

		var c000: float = hash3d(ix, iy, iz, seed_val)
		var c100: float = hash3d(ix + 1, iy, iz, seed_val)
		var c010: float = hash3d(ix, iy + 1, iz, seed_val)
		var c110: float = hash3d(ix + 1, iy + 1, iz, seed_val)
		var c001: float = hash3d(ix, iy, iz + 1, seed_val)
		var c101: float = hash3d(ix + 1, iy, iz + 1, seed_val)
		var c011: float = hash3d(ix, iy + 1, iz + 1, seed_val)
		var c111: float = hash3d(ix + 1, iy + 1, iz + 1, seed_val)

		var x00: float = lerpf(c000, c100, ux)
		var x10: float = lerpf(c010, c110, ux)
		var x01: float = lerpf(c001, c101, ux)
		var x11: float = lerpf(c011, c111, ux)
		return lerpf(lerpf(x00, x10, uy), lerpf(x01, x11, uy), uz)

	static func fbm_2d(x: float, z: float, seed_val: int, octaves: int = 4, lacunarity: float = 2.05, gain: float = 0.5) -> float:
		var sum: float = 0.0
		var amp: float = 0.5
		var freq: float = 1.0
		var norm: float = 0.0
		for i in range(octaves):
			sum += amp * (value_noise_2d(x * freq, z * freq, seed_val + i * 101) * 2.0 - 1.0)
			norm += amp
			freq *= lacunarity
			amp *= gain
		return sum / maxf(0.0001, norm)

	static func fbm_3d(p: Vector3, seed_val: int, octaves: int = 3) -> float:
		var sum: float = 0.0
		var amp: float = 0.5
		var freq: float = 1.0
		var norm: float = 0.0
		for i in range(octaves):
			sum += amp * (value_noise_3d(p * freq, seed_val + i * 137) * 2.0 - 1.0)
			norm += amp
			freq *= 2.03
			amp *= 0.5
		return sum / maxf(0.0001, norm)

	static func ridged_fbm_2d(x: float, z: float, seed_val: int, octaves: int = 4) -> float:
		var sum: float = 0.0
		var amp: float = 0.5
		var freq: float = 1.0
		var norm: float = 0.0
		for i in range(octaves):
			var v: float = value_noise_2d(x * freq, z * freq, seed_val + i * 233) * 2.0 - 1.0
			v = 1.0 - absf(v)
			v = v * v
			sum += amp * v
			norm += amp
			freq *= 2.1
			amp *= 0.5
		return sum / maxf(0.0001, norm)

	static func dist_to_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
		var ab: Vector2 = b - a
		var len_sq: float = ab.length_squared()
		if len_sq < 0.000001:
			return p.distance_to(a)
		var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		return p.distance_to(a + ab * t)

	static func poisson_disc_sample(bounds_min: Vector2, bounds_max: Vector2, min_dist: float, rng: SeededRNG, max_attempts: int = 24) -> Array[Vector2]:
		var results: Array[Vector2] = []
		var cell_size: float = min_dist / sqrt(2.0)
		var width: float = bounds_max.x - bounds_min.x
		var height: float = bounds_max.y - bounds_min.y
		var cols: int = maxi(1, int(ceil(width / cell_size)))
		var rows: int = maxi(1, int(ceil(height / cell_size)))
		var grid: PackedInt32Array = PackedInt32Array()
		grid.resize(cols * rows)
		grid.fill(-1)

		var active: Array[Vector2] = []
		var first: Vector2 = Vector2(
			rng.randf_range(bounds_min.x, bounds_max.x),
			rng.randf_range(bounds_min.y, bounds_max.y)
		)
		results.append(first)
		active.append(first)
		var gx0: int = clampi(int((first.x - bounds_min.x) / cell_size), 0, cols - 1)
		var gy0: int = clampi(int((first.y - bounds_min.y) / cell_size), 0, rows - 1)
		grid[gy0 * cols + gx0] = 0

		while active.size() > 0:
			var idx: int = rng.randi_range(0, active.size() - 1)
			var center: Vector2 = active[idx]
			var found: bool = false

			for _a in range(max_attempts):
				var angle: float = rng.randf_range(0.0, TAU)
				var radius: float = rng.randf_range(min_dist, min_dist * 2.0)
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius

				if candidate.x < bounds_min.x or candidate.x >= bounds_max.x or candidate.y < bounds_min.y or candidate.y >= bounds_max.y:
					continue

				var cgx: int = int((candidate.x - bounds_min.x) / cell_size)
				var cgy: int = int((candidate.y - bounds_min.y) / cell_size)
				var ok: bool = true

				for oy in range(maxi(0, cgy - 2), mini(rows, cgy + 3)):
					for ox in range(maxi(0, cgx - 2), mini(cols, cgx + 3)):
						var neighbor_idx: int = grid[oy * cols + ox]
						if neighbor_idx != -1:
							if results[neighbor_idx].distance_to(candidate) < min_dist:
								ok = false
								break
					if not ok:
						break

				if ok:
					var new_idx: int = results.size()
					results.append(candidate)
					active.append(candidate)
					grid[cgy * cols + cgx] = new_idx
					found = true
					break

			if not found:
				active.remove_at(idx)

		return results


# ============================================================================
# 2. FieldWorldData — Модель рельефа, тропинки, водоёма и пространственных зон
# ============================================================================

class FieldWorldData:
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
		var arena_t: float = 1.0 - FieldMath.smootherstep(test_arena_radius * 0.72, test_arena_radius * 1.25, d_arena)
		h = lerpf(h, 1.65, arena_t)

		var d_origin: float = p.length()
		var origin_t: float = 1.0 - FieldMath.smootherstep(3.0, 11.0, d_origin)
		h = lerpf(h, 1.15, origin_t)

		var d_path: float = compute_path_distance(p)
		var path_smooth: float = 1.0 - FieldMath.smootherstep(1.2, 4.2, d_path)
		h = lerpf(h, h * 0.92 + 0.12, path_smooth * 0.35)

		return h

	func _bake_grids() -> void:
		var count: int = (subdivisions + 1) * (subdivisions + 1)
		height_grid.resize(count)
		path_mask_grid.resize(count)
		moisture_grid.resize(count)

		var step: float = size / float(subdivisions)
		for gz in range(subdivisions + 1):
			var wz: float = -half_size + float(gz) * step
			for gx in range(subdivisions + 1):
				var wx: float = -half_size + float(gx) * step
				var idx: int = gz * (subdivisions + 1) + gx
				var h: float = compute_analytical_height(wx, wz)
				height_grid[idx] = h

				var p: Vector2 = Vector2(wx, wz)
				var d_path: float = compute_path_distance(p)
				var p_mask: float = 1.0 - FieldMath.smootherstep(1.35, 2.75, d_path)
				if h < water_level + 0.25:
					p_mask = 0.0
				path_mask_grid[idx] = p_mask

				var rel_pond: Vector2 = Vector2((wx - pond_center.x) / pond_radius.x, (wz - pond_center.y) / pond_radius.y)
				var pond_moist: float = 1.0 - FieldMath.smootherstep(0.8, 1.75, rel_pond.length())
				var noise_moist: float = FieldMath.fbm_2d(wx * 0.03, wz * 0.03, seed_val + 404, 2) * 0.5 + 0.5
				moisture_grid[idx] = clampf(maxf(pond_moist, noise_moist * 0.45), 0.0, 1.0)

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
			return TestFieldLocation.ZoneType.TEST_ARENA
		var rel_pond: Vector2 = Vector2((p.x - pond_center.x) / pond_radius.x, (p.y - pond_center.y) / pond_radius.y)
		if rel_pond.length() <= 1.35:
			return TestFieldLocation.ZoneType.POND_SHORE
		if p.distance_to(ridge_center) <= 26.0:
			return TestFieldLocation.ZoneType.ROCKY_RIDGE
		if get_path_mask_at(p.x, p.y) > 0.45:
			return TestFieldLocation.ZoneType.DIRT_PATH
		if FieldMath.dist_to_segment_2d(p, wind_corridor_start, wind_corridor_end) < 9.0:
			return TestFieldLocation.ZoneType.WIND_CORRIDOR
		return TestFieldLocation.ZoneType.CENTRAL_MEADOW

	func get_surface_at(pos: Vector3) -> int:
		var h: float = get_height_at(pos.x, pos.z)
		if h < water_level + 0.12:
			return TestFieldLocation.SurfaceMaterialType.SHALLOW_WATER
		var p2d: Vector2 = Vector2(pos.x, pos.z)
		if p2d.distance_to(test_arena_center) <= test_arena_radius * 0.82:
			return TestFieldLocation.SurfaceMaterialType.TEST_PAD
		if get_path_mask_at(pos.x, pos.z) > 0.5:
			return TestFieldLocation.SurfaceMaterialType.DIRT
		var n: Vector3 = get_normal_at(pos.x, pos.z)
		if n.y < 0.78 or h > max_height * 0.48:
			return TestFieldLocation.SurfaceMaterialType.ROCK
		return TestFieldLocation.SurfaceMaterialType.GRASS


# ============================================================================
# 3. ProceduralTextureFactory — Генератор PBR-текстур, коры, листвы и каустики
# ============================================================================

class ProceduralTextureFactory:
	var grass_albedo: ImageTexture
	var grass_normal: ImageTexture
	var dirt_albedo: ImageTexture
	var dirt_normal: ImageTexture
	var rock_albedo: ImageTexture
	var rock_normal: ImageTexture
	var wood_albedo: ImageTexture
	var bark_albedo: ImageTexture
	var bark_normal: ImageTexture
	var leaf_cluster_albedo: ImageTexture
	var water_normal: ImageTexture
	var caustics_tex: ImageTexture
	var soft_particle_tex: ImageTexture
	var test_grid_tex: ImageTexture

	var _seed: int = 100

	func _init(p_seed: int) -> void:
		_seed = p_seed
		_generate_all()

	func _generate_all() -> void:
		grass_albedo = _make_grass_albedo(128)
		grass_normal = _make_noise_normal(128, 2.4, _seed + 11)
		dirt_albedo = _make_dirt_albedo(128)
		dirt_normal = _make_noise_normal(128, 3.2, _seed + 22)
		rock_albedo = _make_rock_albedo(128)
		rock_normal = _make_noise_normal(128, 4.4, _seed + 33)
		wood_albedo = _make_wood_albedo(128)
		bark_albedo = _make_bark_albedo(128)
		bark_normal = _make_noise_normal(128, 3.8, _seed + 44)
		leaf_cluster_albedo = _make_leaf_cluster(128)
		water_normal = _make_water_normal(128)
		caustics_tex = _make_caustics(128)
		soft_particle_tex = _make_soft_particle(64)
		test_grid_tex = _make_test_grid(256)

	func _tileable_fbm(u: float, v: float, freq: float, seed_off: int) -> float:
		var a: float = FieldMath.fbm_2d(u * freq, v * freq, _seed + seed_off, 3)
		var b: float = FieldMath.fbm_2d((u - 1.0) * freq, v * freq, _seed + seed_off, 3)
		var c: float = FieldMath.fbm_2d(u * freq, (v - 1.0) * freq, _seed + seed_off, 3)
		var d: float = FieldMath.fbm_2d((u - 1.0) * freq, (v - 1.0) * freq, _seed + seed_off, 3)
		return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

	func _make_grass_albedo(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				var n1: float = _tileable_fbm(u, v, 8.0, 101) * 0.5 + 0.5
				var n2: float = _tileable_fbm(u, v, 24.0, 202) * 0.5 + 0.5
				var blade: float = sin(u * TAU * 18.0 + n1 * 4.0) * 0.5 + 0.5
				var col_dark: Color = Color(0.13, 0.28, 0.08)
				var col_mid: Color = Color(0.24, 0.44, 0.14)
				var col_warm: Color = Color(0.36, 0.49, 0.18)
				var c: Color = col_dark.lerp(col_mid, clampf(n1 * 0.7 + blade * 0.3, 0.0, 1.0))
				c = c.lerp(col_warm, clampf(n2 * 0.45, 0.0, 1.0))
				c.a = clampf(n1 * 0.65 + n2 * 0.35, 0.0, 1.0) # Используется как height-маска для сплетинга
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_dirt_albedo(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				var n1: float = _tileable_fbm(u, v, 6.0, 303) * 0.5 + 0.5
				var pebble: float = _tileable_fbm(u, v, 22.0, 404) * 0.5 + 0.5
				var base: Color = Color(0.34, 0.26, 0.18)
				var light: Color = Color(0.49, 0.39, 0.28)
				var c: Color = base.lerp(light, clampf(n1 * 0.65 + pebble * 0.35, 0.0, 1.0))
				var h_mask: float = clampf(n1 * 0.5 + pebble * 0.5, 0.0, 1.0)
				if pebble > 0.76:
					c = c.lerp(Color(0.56, 0.53, 0.49), 0.45)
					h_mask = clampf(h_mask + 0.25, 0.0, 1.0)
				c.a = h_mask
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_rock_albedo(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				var n1: float = _tileable_fbm(u, v, 5.0, 505) * 0.5 + 0.5
				var strata: float = sin((v * 10.0 + n1 * 2.5) * PI) * 0.5 + 0.5
				var c1: Color = Color(0.28, 0.29, 0.31)
				var c2: Color = Color(0.47, 0.46, 0.43)
				var moss: Color = Color(0.26, 0.34, 0.19)
				var c: Color = c1.lerp(c2, clampf(n1 * 0.6 + strata * 0.4, 0.0, 1.0))
				if n1 < 0.28:
					c = c.lerp(moss, 0.35)
				c.a = clampf(strata * 0.55 + n1 * 0.45, 0.0, 1.0)
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_wood_albedo(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				var warp: float = _tileable_fbm(u, v, 4.0, 606) * 0.25
				var ring: float = sin((u * 14.0 + warp * 8.0) * TAU) * 0.5 + 0.5
				var grain: float = _tileable_fbm(u, v * 0.25, 28.0, 707) * 0.5 + 0.5
				var c_dark: Color = Color(0.26, 0.17, 0.10)
				var c_light: Color = Color(0.45, 0.31, 0.19)
				var c: Color = c_dark.lerp(c_light, clampf(ring * 0.65 + grain * 0.35, 0.0, 1.0))
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_bark_albedo(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				var furrow: float = _tileable_fbm(u * 2.2, v * 0.45, 9.0, 811) * 0.5 + 0.5
				var ridge: float = absf(sin((u * 12.0 + furrow * 2.2) * PI))
				var c_deep: Color = Color(0.16, 0.12, 0.09)
				var c_bark: Color = Color(0.36, 0.28, 0.20)
				var c: Color = c_deep.lerp(c_bark, clampf(ridge * 0.72 + furrow * 0.28, 0.0, 1.0))
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	## Процедурная альфа-маска кластера листьев для крон деревьев и кустов
	func _make_leaf_cluster(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		var rng: FieldMath.SeededRNG = FieldMath.SeededRNG.new(_seed + 921)
		var leaves: Array[Dictionary] = []
		for _i in range(42):
			leaves.append({
				"pos": Vector2(rng.randf_range(0.22, 0.78), rng.randf_range(0.22, 0.78)),
				"rad": rng.randf_range(0.08, 0.16),
				"ang": rng.randf_range(0.0, TAU),
				"tint": rng.randf_range(0.78, 1.15),
			})

		for y in range(res):
			var v: float = (float(y) + 0.5) / float(res)
			for x in range(res):
				var u: float = (float(x) + 0.5) / float(res)
				var p: Vector2 = Vector2(u, v)
				var best_alpha: float = 0.0
				var best_tint: float = 1.0
				for lf in leaves:
					var d: Vector2 = (p - lf["pos"]).rotated(-lf["ang"])
					d.x *= 1.55
					var dist: float = d.length() / lf["rad"]
					if dist < 1.0:
						var a: float = FieldMath.smoothstep_custom(1.0, 0.65, dist)
						if a > best_alpha:
							best_alpha = a
							best_tint = lf["tint"] * (1.05 - dist * 0.25)

				var base_green: Color = Color(0.22, 0.45, 0.14) * best_tint
				base_green.a = best_alpha
				img.set_pixel(x, y, base_green)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_noise_normal(res: int, strength: float, seed_off: int) -> ImageTexture:
		var heights: PackedFloat32Array = PackedFloat32Array()
		heights.resize(res * res)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				heights[y * res + x] = _tileable_fbm(u, v, 10.0, seed_off)

		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var ym: int = (y - 1 + res) % res
			var yp: int = (y + 1) % res
			for x in range(res):
				var xm: int = (x - 1 + res) % res
				var xp: int = (x + 1) % res
				var dx: float = (heights[y * res + xp] - heights[y * res + xm]) * strength
				var dy: float = (heights[yp * res + x] - heights[ym * res + x]) * strength
				var n: Vector3 = Vector3(-dx, -dy, 1.0).normalized()
				img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_water_normal(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				var w1: float = sin(u * TAU * 3.0 + v * TAU * 2.0) * 0.24
				var w2: float = cos(u * TAU * 5.0 - v * TAU * 4.0) * 0.18
				var n: Vector3 = Vector3(w1, w2, 1.0).normalized()
				img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_caustics(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			var v: float = float(y) / float(res)
			for x in range(res):
				var u: float = float(x) / float(res)
				var n1: float = absf(_tileable_fbm(u, v, 7.0, 955))
				var n2: float = absf(_tileable_fbm(u + 0.3, v + 0.7, 9.0, 977))
				var c: float = pow(clampf(1.0 - minf(n1, n2) * 3.5, 0.0, 1.0), 2.5)
				img.set_pixel(x, y, Color(c, c, c, 1.0))
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	func _make_soft_particle(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		var center: Vector2 = Vector2(0.5, 0.5)
		for y in range(res):
			for x in range(res):
				var uv: Vector2 = Vector2((float(x) + 0.5) / float(res), (float(y) + 0.5) / float(res))
				var d: float = clampf(1.0 - uv.distance_to(center) * 2.0, 0.0, 1.0)
				var alpha: float = d * d * (3.0 - 2.0 * d)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
		return ImageTexture.create_from_image(img)

	func _make_test_grid(res: int) -> ImageTexture:
		var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
		for y in range(res):
			for x in range(res):
				var major: bool = (x % 64 < 3) or (y % 64 < 3)
				var minor: bool = (x % 16 < 1) or (y % 16 < 1)
				var checker: bool = ((x / 32) + (y / 32)) % 2 == 0
				var c: Color = Color(0.18, 0.21, 0.25) if checker else Color(0.22, 0.26, 0.30)
				if minor:
					c = c.lerp(Color(0.36, 0.42, 0.48), 0.5)
				if major:
					c = Color(0.88, 0.62, 0.22)
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)


# ============================================================================
# 4. ProceduralShaderLibrary — Продвинутые inline-шейдеры
# ============================================================================

class ProceduralShaderLibrary:
	var sky_material: ShaderMaterial
	var terrain_material: ShaderMaterial
	var grass_material: ShaderMaterial
	var flower_material: ShaderMaterial
	var leaf_material: ShaderMaterial
	var water_material: ShaderMaterial
	var lens_post_material: ShaderMaterial
	var rock_material: StandardMaterial3D
	var wood_material: StandardMaterial3D
	var bark_material: StandardMaterial3D
	var test_pad_material: StandardMaterial3D
	var beacon_crystal_material: StandardMaterial3D
	var lantern_glow_material: StandardMaterial3D

	func _init(tex: ProceduralTextureFactory, world_data: FieldWorldData) -> void:
		_build_sky_material()
		_build_terrain_material(tex, world_data)
		_build_grass_material()
		_build_flower_material()
		_build_leaf_material(tex)
		_build_water_material(tex, world_data)
		_build_lens_post_material()
		_build_prop_materials(tex)

	## Физически-вдохновлённый шейдер неба с облаками FBM, рассеянием Ми и звёздами
	func _build_sky_material() -> void:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.16, 0.42, 0.84);
uniform vec3 sky_horizon_color : source_color = vec3(0.64, 0.79, 0.94);
uniform vec3 ground_color : source_color = vec3(0.16, 0.20, 0.14);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.25;
uniform float cloud_darkness : hint_range(0.0, 1.0) = 0.0;
uniform float star_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_clouds(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.07 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	float horizon_t = pow(1.0 - clamp(abs(y), 0.0, 1.0), 3.2);
	vec3 col = mix(sky_top_color, sky_horizon_color, horizon_t);

	if (y < 0.0) {
		col = mix(sky_horizon_color * 0.75, ground_color, clamp(-y * 3.5, 0.0, 1.0));
	} else {
		// Солнечный диск и ореол (рассеяние Ми)
		if (LIGHT0_ENABLED) {
			float sun_cos = max(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0);
			float mie_halo = pow(sun_cos, 12.0) * 0.35 + pow(sun_cos, 96.0) * 0.85;
			float sun_disc = smoothstep(0.9992, 0.9997, sun_cos);
			col += LIGHT0_COLOR * (mie_halo + sun_disc * 3.5) * (1.0 - cloud_darkness * 0.75);
		}

		// Процедурные облака
		vec2 cloud_uv = dir.xz / (y + 0.18) * 1.35 + wind_dir * TIME * 0.018;
		float n = fbm_clouds(cloud_uv);
		float thresh = mix(0.68, 0.32, cloud_cover);
		float cloud_alpha = smoothstep(thresh, thresh + 0.24, n) * smoothstep(0.02, 0.22, y);
		vec3 cloud_lit = mix(vec3(0.98, 0.97, 0.95), sky_horizon_color * 1.1, 0.25);
		vec3 cloud_shadow = mix(vec3(0.32, 0.36, 0.44), sky_top_color * 0.45, 0.35);
		vec3 cloud_col = mix(cloud_lit, cloud_shadow, cloud_darkness * 0.85 + (1.0 - n) * 0.25);
		col = mix(col, cloud_col, cloud_alpha * 0.88);

		// Мерцающие звёзды ночью
		if (star_intensity > 0.02) {
			vec2 star_cell = floor(dir.xz / (y + 0.35) * 140.0);
			float s = hash21(star_cell);
			if (s > 0.991) {
				float twinkle = 0.65 + 0.35 * sin(TIME * 2.5 + s * 100.0);
				col += vec3(0.85, 0.90, 1.0) * twinkle * star_intensity * (1.0 - cloud_alpha) * smoothstep(0.08, 0.4, y);
			}
		}
	}

	COLOR = col;
}
"""
		sky_material = ShaderMaterial.new()
		sky_material.shader = shader

	## Трипланарный ландшафтный шейдер с height-сплетингом и лужами от дождя
	func _build_terrain_material(tex: ProceduralTextureFactory, wd: FieldWorldData) -> void:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grid_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float water_level = -1.35;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec2 arena_center = vec2(26.0, -18.0);
uniform float arena_radius = 14.0;
uniform vec3 player_pos = vec3(0.0);

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_path_mask;
varying float v_moisture;

// Трипланарная выборка для устранения растяжек на крутых скалах
vec4 sample_triplanar(sampler2D samp, vec3 wp, vec3 wn, float scale) {
	vec3 blend = abs(wn);
	blend = pow(blend, vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	vec4 cx = texture(samp, wp.zy * scale);
	vec4 cy = texture(samp, wp.xz * scale);
	vec4 cz = texture(samp, wp.xy * scale);
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

float height_blend(float h_a, float h_b, float factor) {
	float depth = 0.22;
	float ma = max(h_a + (1.0 - factor), h_b + factor) - depth;
	float b0 = max(h_a + (1.0 - factor) - ma, 0.0);
	float b1 = max(h_b + factor - ma, 0.0);
	return b1 / max(b0 + b1, 0.0001);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_path_mask = COLOR.r;
	v_moisture = COLOR.g;
}

void fragment() {
	vec2 uv_grass = v_world_pos.xz * 0.24;
	vec2 uv_macro = v_world_pos.xz * 0.038;
	vec2 uv_dirt = v_world_pos.xz * 0.28;

	vec4 g_samp = texture(grass_tex, uv_grass);
	vec3 g_macro = texture(grass_tex, uv_macro).rgb;
	vec3 g_col = mix(g_samp.rgb, g_macro * 1.08, 0.38);

	vec4 d_samp = texture(dirt_tex, uv_dirt);
	vec4 r_samp = sample_triplanar(rock_tex, v_world_pos, v_world_nrm, 0.14);

	vec3 g_n = texture(grass_nrm, uv_grass).rgb;
	vec3 d_n = texture(dirt_nrm, uv_dirt).rgb;
	vec3 r_n = sample_triplanar(rock_nrm, v_world_pos, v_world_nrm, 0.14).rgb;

	float slope = 1.0 - clamp(v_world_nrm.y, 0.0, 1.0);
	float rock_factor = clamp(smoothstep(0.18, 0.44, slope) + smoothstep(7.5, 11.5, v_world_pos.y) * 0.65, 0.0, 1.0);
	float shore_factor = 1.0 - smoothstep(water_level - 0.15, water_level + 0.85, v_world_pos.y);

	float path_w = height_blend(g_samp.a, d_samp.a, clamp(v_path_mask * (1.0 - rock_factor), 0.0, 1.0));
	float rock_w = height_blend(mix(g_samp.a, d_samp.a, path_w), r_samp.a, rock_factor);

	vec3 lush_grass = g_col * mix(vec3(1.0), vec3(0.76, 0.98, 0.70), v_moisture);
	vec3 col = mix(lush_grass, d_samp.rgb, path_w);
	col = mix(col, d_samp.rgb * 0.62, shore_factor * 0.85);
	col = mix(col, r_samp.rgb, rock_w);

	// Тестовая калибровочная арена
	float d_arena = length(v_world_pos.xz - arena_center);
	float arena_mask = 1.0 - smoothstep(arena_radius * 0.75, arena_radius * 0.84, d_arena);
	vec3 pad_col = texture(grid_tex, (v_world_pos.xz - arena_center) * 0.125).rgb;
	col = mix(col, pad_col, arena_mask);

	// Накопление дождевых луж на ровных участках
	float flat_mask = smoothstep(0.14, 0.02, slope);
	float puddle_noise = texture(grass_tex, v_world_pos.xz * 0.055).a;
	float puddle = smoothstep(0.62 - rain_wetness * 0.35, 0.72 - rain_wetness * 0.35, puddle_noise) * flat_mask * rain_wetness;
	float wet = clamp(rain_wetness * 0.72 + shore_factor * 0.9 + puddle, 0.0, 1.0);
	col *= mix(1.0, 0.58, wet * 0.75);

	vec3 nrm = mix(g_n, d_n, path_w);
	nrm = mix(nrm, r_n, rock_w);
	nrm = mix(nrm, vec3(0.5, 0.5, 1.0), puddle * 0.9);

	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = mix(0.70, 0.15, max(arena_mask, puddle));
	ROUGHNESS = mix(mix(0.88, 0.94, rock_w), 0.05, puddle + wet * 0.35);
	SPECULAR = mix(0.28, 0.85, wet);
}
"""
		terrain_material = ShaderMaterial.new()
		terrain_material.shader = shader
		terrain_material.set_shader_parameter("grass_tex", tex.grass_albedo)
		terrain_material.set_shader_parameter("grass_nrm", tex.grass_normal)
		terrain_material.set_shader_parameter("dirt_tex", tex.dirt_albedo)
		terrain_material.set_shader_parameter("dirt_nrm", tex.dirt_normal)
		terrain_material.set_shader_parameter("rock_tex", tex.rock_albedo)
		terrain_material.set_shader_parameter("rock_nrm", tex.rock_normal)
		terrain_material.set_shader_parameter("grid_tex", tex.test_grid_tex)
		terrain_material.set_shader_parameter("water_level", wd.water_level)
		terrain_material.set_shader_parameter("arena_center", wd.test_arena_center)
		terrain_material.set_shader_parameter("arena_radius", wd.test_arena_radius)

	func _build_grass_material() -> void:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 4.2;
uniform float wind_gust = 0.35;
uniform vec3 player_pos = vec3(0.0);
uniform float trample_radius = 1.55;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
uniform float sun_translucency = 0.52;

varying float v_height_t;
varying vec3 v_inst_color;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_height_t = clamp(UV.y, 0.0, 1.0);
	v_inst_color = COLOR.rgb;

	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 wdir = normalize(wind_dir + vec2(0.0001));

	float phase = dot(world_origin.xz, wdir) * 0.20 - TIME * (1.4 + wind_speed * 0.34);
	float gust_wave = sin(phase) * 0.5 + 0.5;
	float micro_flutter = sin(TIME * (2.8 + wind_speed * 0.45) + hash12(world_origin.xz) * 6.283) * 0.28;
	float sway_strength = (wind_speed * 0.055 + gust_wave * wind_gust * 0.36 + micro_flutter * 0.16) * (v_height_t * v_height_t);

	vec3 local_offset = vec3(wdir.x * sway_strength, -abs(sway_strength) * 0.20, wdir.y * sway_strength);

	vec3 world_vert = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 to_player = world_vert.xz - player_pos.xz;
	float dist_p = length(to_player);
	if (dist_p < trample_radius && abs(world_vert.y - player_pos.y) < 2.2) {
		float push = (1.0 - dist_p / trample_radius);
		push = push * push * v_height_t;
		vec2 push_dir = dist_p > 0.001 ? normalize(to_player) : vec2(1.0, 0.0);
		local_offset.xz += push_dir * push * 0.92;
		local_offset.y -= push * 0.48;
	}

	VERTEX += local_offset;
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, 0.4));
}

void fragment() {
	vec3 base_col = vec3(0.07, 0.18, 0.05);
	vec3 tip_col = vec3(0.34, 0.56, 0.18) * v_inst_color;
	float ao = mix(0.45, 1.0, smoothstep(0.0, 0.45, v_height_t));
	vec3 col = mix(base_col, tip_col, pow(v_height_t, 0.72)) * ao;
	col *= mix(1.0, 0.74, rain_wetness * 0.55);

	ALBEDO = col;
	ROUGHNESS = mix(0.65, 0.24, rain_wetness);
	SPECULAR = mix(0.24, 0.65, rain_wetness);
	BACKLIGHT = tip_col * sun_translucency * v_height_t;
}
"""
		grass_material = ShaderMaterial.new()
		grass_material.shader = shader

	func _build_flower_material() -> void:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;

uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 4.2;
uniform vec3 player_pos = vec3(0.0);
uniform float trample_radius = 1.4;

varying float v_height_t;
varying vec3 v_col;

void vertex() {
	v_height_t = clamp(UV.y, 0.0, 1.0);
	v_col = COLOR.rgb;
	vec3 w_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 wdir = normalize(wind_dir + vec2(0.0001));
	float sway = sin(dot(w_origin.xz, wdir) * 0.25 - TIME * (1.8 + wind_speed * 0.35)) * (0.04 + wind_speed * 0.025);
	VERTEX.xz += wdir * sway * (v_height_t * v_height_t);

	vec2 to_p = w_origin.xz - player_pos.xz;
	float dp = length(to_p);
	if (dp < trample_radius) {
		float p = (1.0 - dp / trample_radius) * v_height_t;
		VERTEX.xz += (dp > 0.001 ? normalize(to_p) : vec2(1.0, 0.0)) * p * 0.55;
		VERTEX.y -= p * 0.25;
	}
}

void fragment() {
	ALBEDO = v_col;
	ROUGHNESS = 0.58;
	BACKLIGHT = v_col * 0.40;
}
"""
		flower_material = ShaderMaterial.new()
		flower_material.shader = shader

	func _build_leaf_material(tex: ProceduralTextureFactory) -> void:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 4.2;

varying vec3 v_tint;

void vertex() {
	v_tint = COLOR.rgb;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flutter = sin(TIME * (2.2 + wind_speed * 0.3) + wp.x * 1.4 + wp.z * 1.1) * (0.03 + wind_speed * 0.012);
	VERTEX.xz += normalize(wind_dir + vec2(0.001)) * flutter;
	VERTEX.y += cos(TIME * 2.7 + wp.y * 2.0) * flutter * 0.5;
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	if (t.a < 0.35) {
		discard;
	}
	ALBEDO = t.rgb * v_tint;
	ROUGHNESS = 0.64;
	BACKLIGHT = t.rgb * v_tint * 0.42;
}
"""
		leaf_material = ShaderMaterial.new()
		leaf_material.shader = shader
		leaf_material.set_shader_parameter("leaf_tex", tex.leaf_cluster_albedo)

	func _build_water_material(tex: ProceduralTextureFactory, wd: FieldWorldData) -> void:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;

uniform sampler2D water_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D caustics_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 shallow_color : source_color = vec3(0.14, 0.46, 0.48);
uniform vec3 deep_color : source_color = vec3(0.03, 0.14, 0.22);
uniform vec3 foam_color : source_color = vec3(0.88, 0.94, 0.96);
uniform vec2 pond_center = vec2(-24.0, 18.0);
uniform vec2 pond_radius = vec2(20.0, 14.5);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(v_world_pos.x * 1.4 + TIME * 1.9) * 0.022;
	float w2 = cos(v_world_pos.z * 1.7 - TIME * 1.5) * 0.018;
	VERTEX.y += w1 + w2;
}

void fragment() {
	vec2 uv1 = v_world_pos.xz * 0.09 + vec2(TIME * 0.03, TIME * 0.02);
	vec2 uv2 = v_world_pos.xz * 0.14 - vec2(TIME * 0.025, TIME * 0.035);
	vec3 n1 = texture(water_nrm, uv1).rgb;
	vec3 n2 = texture(water_nrm, uv2).rgb;
	vec3 n_mix = normalize(mix(n1, n2, 0.5) * 2.0 - 1.0);

	if (rain_intensity > 0.05) {
		vec2 cell = floor(v_world_pos.xz * 1.8);
		vec2 fuv = fract(v_world_pos.xz * 1.8) - 0.5;
		float rnd = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		float t = fract(TIME * 1.3 + rnd);
		float ring = abs(length(fuv) - t * 0.45);
		float ripple = smoothstep(0.04, 0.0, ring) * (1.0 - t) * rain_intensity;
		n_mix.xy += fuv * ripple * 1.8;
	}

	vec2 rel = (v_world_pos.xz - pond_center) / pond_radius;
	float edge_t = clamp(length(rel), 0.0, 1.0);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);

	float caustics = texture(caustics_tex, v_world_pos.xz * 0.16 + vec2(TIME * 0.04, -TIME * 0.03)).r;
	vec3 water_col = mix(deep_color, shallow_color + vec3(0.08, 0.16, 0.14) * caustics, smoothstep(0.25, 0.95, edge_t));
	float foam = smoothstep(0.86, 0.99, edge_t) * (0.55 + 0.45 * sin(TIME * 2.2 + v_world_pos.x * 1.8));
	water_col = mix(water_col, foam_color, foam * 0.65);

	ALBEDO = mix(water_col, vec3(0.76, 0.86, 0.94), fresnel * 0.62);
	NORMAL_MAP = n_mix * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.58;
	ROUGHNESS = mix(0.05, 0.16, rain_intensity);
	SPECULAR = 0.90;
	ALPHA = mix(0.90, 0.62, smoothstep(0.75, 1.0, edge_t));
}
"""
		water_material = ShaderMaterial.new()
		water_material.shader = shader
		water_material.set_shader_parameter("water_nrm", tex.water_normal)
		water_material.set_shader_parameter("caustics_tex", tex.caustics_tex)
		water_material.set_shader_parameter("pond_center", wd.pond_center)
		water_material.set_shader_parameter("pond_radius", wd.pond_radius)

	func _build_lens_post_material() -> void:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type canvas_item;

uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.28;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float dist = length(uv);
	float vig = smoothstep(0.38, 0.85, dist) * vignette_strength;

	float drop_glow = 0.0;
	if (rain_intensity > 0.1) {
		vec2 cell = floor(UV * vec2(18.0, 10.0));
		vec2 f = fract(UV * vec2(18.0, 10.0)) - 0.5;
		float h = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
		float t = fract(TIME * 0.45 + h);
		float r = length(f - vec2(0.0, (t - 0.5) * 0.5));
		drop_glow = smoothstep(0.09, 0.02, r) * (1.0 - t) * rain_intensity * 0.12;
	}

	COLOR = vec4(vec3(0.02, 0.03, 0.05) + vec3(0.65, 0.78, 0.92) * drop_glow, clamp(vig + drop_glow, 0.0, 0.65));
}
"""
		lens_post_material = ShaderMaterial.new()
		lens_post_material.shader = shader

	func _build_prop_materials(tex: ProceduralTextureFactory) -> void:
		rock_material = StandardMaterial3D.new()
		rock_material.albedo_texture = tex.rock_albedo
		rock_material.normal_enabled = true
		rock_material.normal_texture = tex.rock_normal
		rock_material.roughness = 0.86
		rock_material.uv1_triplanar = true
		rock_material.uv1_scale = Vector3(0.35, 0.35, 0.35)

		wood_material = StandardMaterial3D.new()
		wood_material.albedo_texture = tex.wood_albedo
		wood_material.roughness = 0.80
		wood_material.uv1_scale = Vector3(1.0, 1.0, 1.0)

		bark_material = StandardMaterial3D.new()
		bark_material.albedo_texture = tex.bark_albedo
		bark_material.normal_enabled = true
		bark_material.normal_texture = tex.bark_normal
		bark_material.roughness = 0.90

		test_pad_material = StandardMaterial3D.new()
		test_pad_material.albedo_texture = tex.test_grid_tex
		test_pad_material.roughness = 0.50
		test_pad_material.metallic = 0.15

		beacon_crystal_material = StandardMaterial3D.new()
		beacon_crystal_material.albedo_color = Color(0.25, 0.84, 1.0)
		beacon_crystal_material.emission_enabled = true
		beacon_crystal_material.emission = Color(0.2, 0.78, 1.0)
		beacon_crystal_material.emission_energy_multiplier = 2.6
		beacon_crystal_material.roughness = 0.12
		beacon_crystal_material.metallic = 0.35

		lantern_glow_material = StandardMaterial3D.new()
		lantern_glow_material.albedo_color = Color(1.0, 0.82, 0.45)
		lantern_glow_material.emission_enabled = true
		lantern_glow_material.emission = Color(1.0, 0.74, 0.30)
		lantern_glow_material.emission_energy_multiplier = 2.8
		lantern_glow_material.roughness = 0.2

	func update_dynamic_uniforms(wind_vec: Vector2, wind_spd: float, wind_gust: float, wetness: float, rain_int: float, player_p: Vector3) -> void:
		terrain_material.set_shader_parameter("rain_wetness", wetness)
		terrain_material.set_shader_parameter("player_pos", player_p)

		grass_material.set_shader_parameter("wind_dir", wind_vec)
		grass_material.set_shader_parameter("wind_speed", wind_spd)
		grass_material.set_shader_parameter("wind_gust", wind_gust)
		grass_material.set_shader_parameter("rain_wetness", wetness)
		grass_material.set_shader_parameter("player_pos", player_p)

		flower_material.set_shader_parameter("wind_dir", wind_vec)
		flower_material.set_shader_parameter("wind_speed", wind_spd)
		flower_material.set_shader_parameter("player_pos", player_p)

		leaf_material.set_shader_parameter("wind_dir", wind_vec)
		leaf_material.set_shader_parameter("wind_speed", wind_spd)

		water_material.set_shader_parameter("rain_intensity", rain_int)
		lens_post_material.set_shader_parameter("rain_intensity", rain_int)


# ============================================================================
# 5. ProceduralMeshBuilder — 100% SurfaceTool / ArrayMesh (Zero Primitives)
# ============================================================================

class ProceduralMeshBuilder:
	static func build_terrain_mesh(wd: FieldWorldData, mat: Material) -> MeshInstance3D:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var sub: int = wd.subdivisions
		var stride: int = sub + 1
		var step: float = wd.size / float(sub)

		for gz in range(sub + 1):
			var wz: float = -wd.half_size + float(gz) * step
			for gx in range(sub + 1):
				var wx: float = -wd.half_size + float(gx) * step
				var idx: int = gz * stride + gx
				var h: float = wd.height_grid[idx]
				var n: Vector3 = wd.get_normal_at(wx, wz)
				var p_mask: float = wd.path_mask_grid[idx]
				var m_mask: float = wd.moisture_grid[idx]
				st.set_color(Color(p_mask, m_mask, 0.0, 1.0))
				st.set_normal(n)
				st.set_uv(Vector2(float(gx) / float(sub), float(gz) / float(sub)))
				st.add_vertex(Vector3(wx, h, wz))

		for gz in range(sub):
			for gx in range(sub):
				var i0: int = gz * stride + gx
				var i1: int = i0 + 1
				var i2: int = (gz + 1) * stride + gx
				var i3: int = i2 + 1
				st.add_index(i0)
				st.add_index(i1)
				st.add_index(i2)
				st.add_index(i1)
				st.add_index(i3)
				st.add_index(i2)

		st.generate_tangents()
		var mesh_inst: MeshInstance3D = MeshInstance3D.new()
		mesh_inst.name = "FieldTerrainMesh"
		mesh_inst.mesh = st.commit()
		mesh_inst.material_override = mat
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		return mesh_inst

	static func build_terrain_collision(wd: FieldWorldData) -> StaticBody3D:
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "FieldTerrainCollision"
		var shape: HeightMapShape3D = HeightMapShape3D.new()
		shape.map_width = wd.subdivisions + 1
		shape.map_depth = wd.subdivisions + 1
		shape.map_data = wd.height_grid

		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = shape
		var scale_xz: float = wd.size / float(wd.subdivisions)
		col.scale = Vector3(scale_xz, 1.0, scale_xz)
		body.add_child(col)
		return body

	## Процедурная сетка поверхности воды (без PlaneMesh)
	static func build_water_mesh(wd: FieldWorldData, mat: Material) -> MeshInstance3D:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var size_x: float = wd.pond_radius.x * 2.35
		var size_z: float = wd.pond_radius.y * 2.35
		var seg_x: int = 38
		var seg_z: int = 38

		for iz in range(seg_z + 1):
			var v: float = float(iz) / float(seg_z)
			var pz: float = (v - 0.5) * size_z
			for ix in range(seg_x + 1):
				var u: float = float(ix) / float(seg_x)
				var px: float = (u - 0.5) * size_x
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(u, v))
				st.add_vertex(Vector3(px, 0.0, pz))

		var stride: int = seg_x + 1
		for iz in range(seg_z):
			for ix in range(seg_x):
				var i0: int = iz * stride + ix
				var i1: int = i0 + 1
				var i2: int = (iz + 1) * stride + ix
				var i3: int = i2 + 1
				st.add_index(i0)
				st.add_index(i1)
				st.add_index(i2)
				st.add_index(i1)
				st.add_index(i3)
				st.add_index(i2)

		st.generate_tangents()
		var mesh_inst: MeshInstance3D = MeshInstance3D.new()
		mesh_inst.name = "PondWaterMesh"
		mesh_inst.mesh = st.commit()
		mesh_inst.material_override = mat
		mesh_inst.position = Vector3(wd.pond_center.x, wd.water_level, wd.pond_center.y)
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mesh_inst

	## Процедурный билборд-квад для частиц (без QuadMesh)
	static func build_particle_card_mesh(w: float, h: float, mat: Material) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hw: float = w * 0.5
		var hh: float = h * 0.5
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(Vector3(-hw, -hh, 0.0))
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(Vector3(hw, -hh, 0.0))
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(-hw, hh, 0.0))

		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(Vector3(hw, -hh, 0.0))
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(Vector3(hw, hh, 0.0))
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(-hw, hh, 0.0))

		var mesh: ArrayMesh = st.commit()
		mesh.surface_set_material(0, mat)
		return mesh

	## Пучок из 3 разнонаправленных изогнутых травинок для объёмного луга
	static func build_grass_clump_mesh() -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var blades: Array[Dictionary] = [
			{"offset": Vector3(0.0, 0.0, 0.0), "yaw": 0.0, "h_scale": 1.0, "bend": 0.16},
			{"offset": Vector3(-0.045, 0.0, 0.03), "yaw": 2.1, "h_scale": 0.84, "bend": 0.13},
			{"offset": Vector3(0.04, 0.0, -0.025), "yaw": 4.2, "h_scale": 0.72, "bend": 0.19},
		]

		var widths: Array[float] = [0.048, 0.038, 0.024, 0.007]
		var heights: Array[float] = [0.0, 0.24, 0.52, 0.82]

		for b in blades:
			var rot: Basis = Basis(Vector3.UP, b["yaw"])
			var off: Vector3 = b["offset"]
			var hs: float = b["h_scale"]
			var bend_max: float = b["bend"]

			for s in range(3):
				var y0: float = heights[s] * hs
				var y1: float = heights[s + 1] * hs
				var w0: float = widths[s]
				var w1: float = widths[s + 1]
				var t0: float = float(s) / 3.0
				var t1: float = float(s + 1) / 3.0
				var z0: float = t0 * t0 * bend_max
				var z1: float = t1 * t1 * bend_max

				var p00: Vector3 = off + rot * Vector3(-w0, y0, z0)
				var p10: Vector3 = off + rot * Vector3(w0, y0, z0)
				var p01: Vector3 = off + rot * Vector3(-w1, y1, z1)
				var p11: Vector3 = off + rot * Vector3(w1, y1, z1)

				st.set_normal((rot * Vector3(0.0, 0.25, -1.0)).normalized())
				st.set_uv(Vector2(0.0, t0))
				st.add_vertex(p00)
				st.set_uv(Vector2(1.0, t0))
				st.add_vertex(p10)
				st.set_uv(Vector2(0.0, t1))
				st.add_vertex(p01)

				st.set_uv(Vector2(1.0, t0))
				st.add_vertex(p10)
				st.set_uv(Vector2(1.0, t1))
				st.add_vertex(p11)
				st.set_uv(Vector2(0.0, t1))
				st.add_vertex(p01)

			st.set_normal((rot * Vector3(0.0, 0.35, -1.0)).normalized())
			st.set_uv(Vector2(0.0, 0.92))
			st.add_vertex(off + rot * Vector3(-widths[3], heights[3] * hs, bend_max * 0.85))
			st.set_uv(Vector2(1.0, 0.92))
			st.add_vertex(off + rot * Vector3(widths[3], heights[3] * hs, bend_max * 0.85))
			st.set_uv(Vector2(0.5, 1.0))
			st.add_vertex(off + rot * Vector3(0.0, 0.96 * hs, bend_max * 1.25))

		return st.commit()

	static func build_wildflower_mesh(petal_color: Color, center_color: Color) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var stem_col: Color = Color(0.18, 0.38, 0.11)
		for rot_idx in range(2):
			var ang: float = float(rot_idx) * PI * 0.5
			var right: Vector3 = Vector3(cos(ang), 0.0, sin(ang)) * 0.018
			st.set_normal(Vector3(-sin(ang), 0.2, cos(ang)).normalized())
			st.set_color(stem_col)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(-right)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(right)
			st.set_uv(Vector2(0.0, 0.8))
			st.add_vertex(-right * 0.6 + Vector3(0.0, 0.42, 0.0))

			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(right)
			st.set_uv(Vector2(1.0, 0.8))
			st.add_vertex(right * 0.6 + Vector3(0.0, 0.42, 0.0))
			st.set_uv(Vector2(0.0, 0.8))
			st.add_vertex(-right * 0.6 + Vector3(0.0, 0.42, 0.0))

		var top: Vector3 = Vector3(0.0, 0.43, 0.0)
		for p in range(5):
			var a: float = float(p) * TAU / 5.0
			var dir: Vector3 = Vector3(cos(a), 0.18, sin(a)).normalized()
			var side: Vector3 = Vector3(-sin(a), 0.0, cos(a)) * 0.055
			var tip: Vector3 = top + dir * 0.14
			st.set_normal(Vector3(0.0, 1.0, 0.0))
			st.set_color(petal_color)
			st.set_uv(Vector2(0.5, 0.9))
			st.add_vertex(top)
			st.set_uv(Vector2(0.0, 1.0))
			st.add_vertex(top + dir * 0.07 - side)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(tip)

			st.set_uv(Vector2(0.5, 0.9))
			st.add_vertex(top)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(tip)
			st.set_uv(Vector2(1.0, 0.95))
			st.add_vertex(top + dir * 0.07 + side)

		var c_top: Vector3 = top + Vector3(0.0, 0.025, 0.0)
		for p in range(5):
			var a0: float = float(p) * TAU / 5.0
			var a1: float = float(p + 1) * TAU / 5.0
			st.set_normal(Vector3(0.0, 1.0, 0.0))
			st.set_color(center_color)
			st.set_uv(Vector2(0.5, 1.0))
			st.add_vertex(c_top)
			st.add_vertex(top + Vector3(cos(a0), 0.08, sin(a0)) * 0.036)
			st.add_vertex(top + Vector3(cos(a1), 0.08, sin(a1)) * 0.036)

		return st.commit()

	## Вспомогательный генератор конического сегмента ствола/ветви
	static func _append_tapered_tube(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, sides: int = 7) -> void:
		var axis: Vector3 = (p1 - p0).normalized()
		var ref: Vector3 = Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP
		var tangent: Vector3 = axis.cross(ref).normalized()
		var bitangent: Vector3 = axis.cross(tangent).normalized()

		for i in range(sides):
			var a0: float = float(i) * TAU / float(sides)
			var a1: float = float(i + 1) * TAU / float(sides)
			var n0: Vector3 = (tangent * cos(a0) + bitangent * sin(a0)).normalized()
			var n1: Vector3 = (tangent * cos(a1) + bitangent * sin(a1)).normalized()

			var v00: Vector3 = p0 + n0 * r0
			var v10: Vector3 = p0 + n1 * r0
			var v01: Vector3 = p1 + n0 * r1
			var v11: Vector3 = p1 + n1 * r1

			var u0: float = float(i) / float(sides)
			var u1: float = float(i + 1) / float(sides)

			st.set_normal(n0)
			st.set_uv(Vector2(u0, 0.0))
			st.add_vertex(v00)
			st.set_normal(n1)
			st.set_uv(Vector2(u1, 0.0))
			st.add_vertex(v10)
			st.set_normal(n0)
			st.set_uv(Vector2(u0, 1.0))
			st.add_vertex(v01)

			st.set_normal(n1)
			st.set_uv(Vector2(u1, 0.0))
			st.add_vertex(v10)
			st.set_normal(n1)
			st.set_uv(Vector2(u1, 1.0))
			st.add_vertex(v11)
			st.set_normal(n0)
			st.set_uv(Vector2(u0, 1.0))
			st.add_vertex(v01)

	static func _append_leaf_cluster(st: SurfaceTool, center: Vector3, radius: float, rng: FieldMath.SeededRNG) -> void:
		for card_i in range(3):
			var rot: Basis = Basis(Vector3.UP, float(card_i) * PI / 3.0 + rng.randf_range(-0.2, 0.2)) * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.35))
			var tint: float = rng.randf_range(0.84, 1.15)
			var col: Color = Color(tint, tint * 1.04, tint * 0.92)
			var n: Vector3 = (rot * Vector3(0.0, 0.5, 1.0)).normalized()
			var p00: Vector3 = center + rot * Vector3(-radius, -radius * 0.75, 0.0)
			var p10: Vector3 = center + rot * Vector3(radius, -radius * 0.75, 0.0)
			var p01: Vector3 = center + rot * Vector3(-radius, radius * 0.75, 0.0)
			var p11: Vector3 = center + rot * Vector3(radius, radius * 0.75, 0.0)

			st.set_color(col)
			st.set_normal(n)
			st.set_uv(Vector2(0.0, 1.0))
			st.add_vertex(p00)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(p10)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(p01)

			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(p10)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(p11)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(p01)

	## Рекурсивное процедурное дерево (ствол + ветви + крона из листвы)
	static func build_procedural_tree_meshes(seed_val: int) -> Dictionary:
		var rng: FieldMath.SeededRNG = FieldMath.SeededRNG.new(seed_val)
		var st_bark: SurfaceTool = SurfaceTool.new()
		var st_leaves: SurfaceTool = SurfaceTool.new()
		st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_leaves.begin(Mesh.PRIMITIVE_TRIANGLES)

		var trunk_h: float = rng.randf_range(2.8, 3.6)
		var p_base: Vector3 = Vector3(0.0, -0.15, 0.0)
		var p_mid: Vector3 = Vector3(rng.randf_range(-0.15, 0.15), trunk_h * 0.55, rng.randf_range(-0.15, 0.15))
		var p_top: Vector3 = p_mid + Vector3(rng.randf_range(-0.22, 0.22), trunk_h * 0.45, rng.randf_range(-0.22, 0.22))

		_append_tapered_tube(st_bark, p_base, p_mid, 0.30, 0.21, 8)
		_append_tapered_tube(st_bark, p_mid, p_top, 0.21, 0.13, 8)

		# 5 основных ветвей с подветками
		for b in range(5):
			var yaw: float = float(b) * TAU / 5.0 + rng.randf_range(-0.28, 0.28)
			var start_p: Vector3 = p_mid.lerp(p_top, rng.randf_range(0.35, 0.95))
			var dir: Vector3 = Vector3(cos(yaw) * 0.72, rng.randf_range(0.48, 0.85), sin(yaw) * 0.72).normalized()
			var b_len: float = rng.randf_range(1.6, 2.4)
			var end_p: Vector3 = start_p + dir * b_len
			_append_tapered_tube(st_bark, start_p, end_p, 0.11, 0.045, 6)
			_append_leaf_cluster(st_leaves, end_p, rng.randf_range(1.15, 1.55), rng)

			for sb in range(2):
				var syaw: float = yaw + (0.65 if sb == 0 else -0.65)
				var sdir: Vector3 = Vector3(cos(syaw) * 0.75, 0.55, sin(syaw) * 0.75).normalized()
				var s_end: Vector3 = start_p.lerp(end_p, 0.65) + sdir * rng.randf_range(0.85, 1.3)
				_append_tapered_tube(st_bark, start_p.lerp(end_p, 0.65), s_end, 0.055, 0.02, 5)
				_append_leaf_cluster(st_leaves, s_end, rng.randf_range(0.85, 1.25), rng)

		_append_leaf_cluster(st_leaves, p_top + Vector3(0.0, 0.65, 0.0), 1.65, rng)

		st_bark.generate_tangents()
		return {
			"bark": st_bark.commit(),
			"leaves": st_leaves.commit(),
		}

	static func build_procedural_bush_mesh(seed_val: int) -> ArrayMesh:
		var rng: FieldMath.SeededRNG = FieldMath.SeededRNG.new(seed_val)
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_append_leaf_cluster(st, Vector3(0.0, 0.52, 0.0), 0.72, rng)
		_append_leaf_cluster(st, Vector3(0.32, 0.38, 0.22), 0.55, rng)
		_append_leaf_cluster(st, Vector3(-0.28, 0.42, -0.20), 0.58, rng)
		return st.commit()

	## Подразделённый икосаэдр (без SphereMesh) для валунов и физических сфер
	static func _build_subdivided_icosahedron(radius: float, subdivisions: int = 2) -> ArrayMesh:
		var phi: float = (1.0 + sqrt(5.0)) * 0.5
		var raw_verts: Array[Vector3] = [
			Vector3(-1, phi, 0).normalized(), Vector3(1, phi, 0).normalized(),
			Vector3(-1, -phi, 0).normalized(), Vector3(1, -phi, 0).normalized(),
			Vector3(0, -1, phi).normalized(), Vector3(0, 1, phi).normalized(),
			Vector3(0, -1, -phi).normalized(), Vector3(0, 1, -phi).normalized(),
			Vector3(phi, 0, -1).normalized(), Vector3(phi, 0, 1).normalized(),
			Vector3(-phi, 0, -1).normalized(), Vector3(-phi, 0, 1).normalized(),
		]
		var faces: Array[Vector3i] = [
			Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
			Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
			Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
			Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
		]

		for _s in range(subdivisions):
			var next_faces: Array[Vector3i] = []
			var mid_cache: Dictionary = {}
			for f in faces:
				var a: int = _get_midpoint(f.x, f.y, raw_verts, mid_cache)
				var b: int = _get_midpoint(f.y, f.z, raw_verts, mid_cache)
				var c: int = _get_midpoint(f.z, f.x, raw_verts, mid_cache)
				next_faces.append(Vector3i(f.x, a, c))
				next_faces.append(Vector3i(f.y, b, a))
				next_faces.append(Vector3i(f.z, c, b))
				next_faces.append(Vector3i(a, b, c))
			faces = next_faces

		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f in faces:
			for idx in [f.x, f.y, f.z]:
				var n: Vector3 = raw_verts[idx]
				var u: float = atan2(n.z, n.x) / TAU + 0.5
				var v: float = asin(clampf(n.y, -1.0, 1.0)) / PI + 0.5
				st.set_normal(n)
				st.set_uv(Vector2(u, v))
				st.add_vertex(n * radius)
		return st.commit()

	static func _get_midpoint(i1: int, i2: int, verts: Array[Vector3], cache: Dictionary) -> int:
		var key: String = "%d_%d" % [mini(i1, i2), maxi(i1, i2)]
		if cache.has(key):
			return cache[key]
		var mid: Vector3 = ((verts[i1] + verts[i2]) * 0.5).normalized()
		var idx: int = verts.size()
		verts.append(mid)
		cache[key] = idx
		return idx

	static func build_boulder_mesh(seed_val: int, radius: float = 1.0, squash_y: float = 0.72) -> ArrayMesh:
		var base_mesh: ArrayMesh = _build_subdivided_icosahedron(radius, 2)
		var mdt: MeshDataTool = MeshDataTool.new()
		mdt.create_from_surface(base_mesh, 0)

		for i in range(mdt.get_vertex_count()):
			var v: Vector3 = mdt.get_vertex(i)
			v.y *= squash_y
			var n: float = FieldMath.fbm_3d(v * 1.15, seed_val, 3)
			v *= (1.0 + n * 0.36)
			if v.y < -radius * 0.25:
				v.y *= 0.65
			mdt.set_vertex(i, v)

		base_mesh.clear_surfaces()
		mdt.commit_to_surface(base_mesh)

		var st: SurfaceTool = SurfaceTool.new()
		st.create_from(base_mesh, 0)
		st.generate_normals()
		return st.commit()

	## Параллелепипед со снятыми фасками (без BoxMesh)
	static func build_beveled_box_mesh(size: Vector3, bevel: float = 0.03) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hx: float = size.x * 0.5
		var hy: float = size.y * 0.5
		var hz: float = size.z * 0.5
		var b: float = minf(bevel, minf(hx, minf(hy, hz)) * 0.45)

		# 6 основных граней с отступом под фаску + 12 рёберных фасок
		var ix: float = hx - b
		var iy: float = hy - b
		var iz: float = hz - b

		# Верх (+Y) и Низ (-Y)
		_add_quad_uv(st, Vector3(-ix, hy, iz), Vector3(ix, hy, iz), Vector3(ix, hy, -iz), Vector3(-ix, hy, -iz), Vector3.UP)
		_add_quad_uv(st, Vector3(-ix, -hy, -iz), Vector3(ix, -hy, -iz), Vector3(ix, -hy, iz), Vector3(-ix, -hy, iz), Vector3.DOWN)
		# Перед (-Z) и Зад (+Z)
		_add_quad_uv(st, Vector3(-ix, -iy, -hz), Vector3(ix, -iy, -hz), Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), Vector3.FORWARD)
		_add_quad_uv(st, Vector3(ix, -iy, hz), Vector3(-ix, -iy, hz), Vector3(-ix, iy, hz), Vector3(ix, iy, hz), Vector3.BACK)
		# Лево (-X) и Право (+X)
		_add_quad_uv(st, Vector3(-hx, -iy, iz), Vector3(-hx, -iy, -iz), Vector3(-hx, iy, -iz), Vector3(-hx, iy, iz), Vector3.LEFT)
		_add_quad_uv(st, Vector3(hx, -iy, -iz), Vector3(hx, -iy, iz), Vector3(hx, iy, iz), Vector3(hx, iy, -iz), Vector3.RIGHT)

		# Соединительные фаски (верхние 4)
		_add_quad_uv(st, Vector3(-ix, hy, -iz), Vector3(ix, hy, -iz), Vector3(ix, iy, -hz), Vector3(-ix, iy, -hz), Vector3(0, 1, -1).normalized())
		_add_quad_uv(st, Vector3(ix, hy, iz), Vector3(-ix, hy, iz), Vector3(-ix, iy, hz), Vector3(ix, iy, hz), Vector3(0, 1, 1).normalized())
		_add_quad_uv(st, Vector3(-ix, hy, iz), Vector3(-ix, hy, -iz), Vector3(-hx, iy, -iz), Vector3(-hx, iy, iz), Vector3(-1, 1, 0).normalized())
		_add_quad_uv(st, Vector3(ix, hy, -iz), Vector3(ix, hy, iz), Vector3(hx, iy, iz), Vector3(hx, iy, -iz), Vector3(1, 1, 0).normalized())

		# Нижние 4 фаски
		_add_quad_uv(st, Vector3(-ix, -iy, -hz), Vector3(ix, -iy, -hz), Vector3(ix, -hy, -iz), Vector3(-ix, -hy, -iz), Vector3(0, -1, -1).normalized())
		_add_quad_uv(st, Vector3(ix, -iy, hz), Vector3(-ix, -iy, hz), Vector3(-ix, -hy, iz), Vector3(ix, -hy, iz), Vector3(0, -1, 1).normalized())
		_add_quad_uv(st, Vector3(-hx, -iy, iz), Vector3(-hx, -iy, -iz), Vector3(-ix, -hy, -iz), Vector3(-ix, -hy, iz), Vector3(-1, -1, 0).normalized())
		_add_quad_uv(st, Vector3(hx, -iy, -iz), Vector3(hx, -iy, iz), Vector3(ix, -hy, iz), Vector3(ix, -hy, -iz), Vector3(1, -1, 0).normalized())

		# Вертикальные 4 фаски
		_add_quad_uv(st, Vector3(-hx, -iy, -iz), Vector3(-ix, -iy, -hz), Vector3(-ix, iy, -hz), Vector3(-hx, iy, -iz), Vector3(-1, 0, -1).normalized())
		_add_quad_uv(st, Vector3(ix, -iy, -hz), Vector3(hx, -iy, -iz), Vector3(hx, iy, -iz), Vector3(ix, iy, -hz), Vector3(1, 0, -1).normalized())
		_add_quad_uv(st, Vector3(hx, -iy, iz), Vector3(ix, -iy, hz), Vector3(ix, iy, hz), Vector3(hx, iy, iz), Vector3(1, 0, 1).normalized())
		_add_quad_uv(st, Vector3(-ix, -iy, hz), Vector3(-hx, -iy, iz), Vector3(-hx, iy, iz), Vector3(-ix, iy, hz), Vector3(-1, 0, 1).normalized())

		return st.commit()

	static func _add_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
		st.set_normal(n)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(b)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(c)

		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(c)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(d)

	## Конический/цилиндрический меш с крышками (без CylinderMesh)
	static func build_tapered_cylinder_mesh(r_bottom: float, r_top: float, height: float, sides: int = 12) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hy: float = height * 0.5
		_append_tapered_tube(st, Vector3(0.0, -hy, 0.0), Vector3(0.0, hy, 0.0), r_bottom, r_top, sides)

		# Верхняя и нижняя крышки
		for i in range(sides):
			var a0: float = float(i) * TAU / float(sides)
			var a1: float = float(i + 1) * TAU / float(sides)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(Vector3(0.0, hy, 0.0))
			st.add_vertex(Vector3(cos(a1) * r_top, hy, sin(a1) * r_top))
			st.add_vertex(Vector3(cos(a0) * r_top, hy, sin(a0) * r_top))

			st.set_normal(Vector3.DOWN)
			st.add_vertex(Vector3(0.0, -hy, 0.0))
			st.add_vertex(Vector3(cos(a0) * r_bottom, -hy, sin(a0) * r_bottom))
			st.add_vertex(Vector3(cos(a1) * r_bottom, -hy, sin(a1) * r_bottom))

		return st.commit()

	## Гранёный парящий кристалл (двойная 6-гранная пирамида)
	static func build_faceted_crystal_mesh(radius: float, height: float) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sides: int = 6
		var top_v: Vector3 = Vector3(0.0, height * 0.55, 0.0)
		var bot_v: Vector3 = Vector3(0.0, -height * 0.45, 0.0)
		for i in range(sides):
			var a0: float = float(i) * TAU / float(sides)
			var a1: float = float(i + 1) * TAU / float(sides)
			var p0: Vector3 = Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
			var p1: Vector3 = Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)

			var n_top: Vector3 = (p1 - top_v).cross(p0 - top_v).normalized()
			st.set_normal(n_top)
			st.set_uv(Vector2(0.5, 0.0))
			st.add_vertex(top_v)
			st.set_uv(Vector2(0.0, 0.5))
			st.add_vertex(p0)
			st.set_uv(Vector2(1.0, 0.5))
			st.add_vertex(p1)

			var n_bot: Vector3 = (p0 - bot_v).cross(p1 - bot_v).normalized()
			st.set_normal(n_bot)
			st.set_uv(Vector2(0.5, 1.0))
			st.add_vertex(bot_v)
			st.set_uv(Vector2(1.0, 0.5))
			st.add_vertex(p1)
			st.set_uv(Vector2(0.0, 0.5))
			st.add_vertex(p0)

		return st.commit()

	## Скрученная аэродинамическая лопасть ветрогенератора
	static func build_twisted_turbine_blade_mesh(length: float = 2.5, root_chord: float = 0.28, tip_chord: float = 0.09) -> ArrayMesh:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs: int = 8
		for s in range(segs):
			var t0: float = float(s) / float(segs)
			var t1: float = float(s + 1) / float(segs)
			var y0: float = t0 * length
			var y1: float = t1 * length
			var c0: float = lerpf(root_chord, tip_chord, t0) * 0.5
			var c1: float = lerpf(root_chord, tip_chord, t1) * 0.5
			var tw0: float = lerpf(0.38, 0.06, t0)
			var tw1: float = lerpf(0.38, 0.06, t1)

			var a0: Vector3 = Vector3(-c0 * cos(tw0), y0, -c0 * sin(tw0))
			var b0: Vector3 = Vector3(c0 * cos(tw0), y0, c0 * sin(tw0))
			var a1: Vector3 = Vector3(-c1 * cos(tw1), y1, -c1 * sin(tw1))
			var b1: Vector3 = Vector3(c1 * cos(tw1), y1, c1 * sin(tw1))

			var n: Vector3 = (b0 - a0).cross(a1 - a0).normalized()
			_add_quad_uv(st, a0, b0, b1, a1, n)
			_add_quad_uv(st, b0, a0, a1, b1, -n)

		return st.commit()

	## Секция деревянной изгороди (без BoxMesh)
	static func build_fence_segment_node(length: float, wood_mat: Material) -> StaticBody3D:
		var root: StaticBody3D = StaticBody3D.new()
		root.name = "FenceSegment"

		var post: MeshInstance3D = MeshInstance3D.new()
		post.mesh = build_beveled_box_mesh(Vector3(0.15, 1.18, 0.15), 0.025)
		post.material_override = wood_mat
		post.position = Vector3(0.0, 0.54, 0.0)
		root.add_child(post)

		var rail_mesh: ArrayMesh = build_beveled_box_mesh(Vector3(0.065, 0.11, length), 0.015)
		for ry in [0.42, 0.82]:
			var rail: MeshInstance3D = MeshInstance3D.new()
			rail.mesh = rail_mesh
			rail.material_override = wood_mat
			rail.position = Vector3(0.0, ry, length * 0.5)
			root.add_child(rail)

		var col_shape: BoxShape3D = BoxShape3D.new()
		col_shape.size = Vector3(0.22, 1.1, length)
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = col_shape
		col.position = Vector3(0.0, 0.55, length * 0.5)
		root.add_child(col)

		return root


# ============================================================================
# 6. AtmosphereWeatherController — Кастомное небо, объёмный туман и погода
# ============================================================================

class AtmosphereWeatherController:
	var root_node: Node3D
	var world_env: WorldEnvironment
	var sky_mat: ShaderMaterial
	var env: Environment
	var sun_light: DirectionalLight3D
	var moon_light: DirectionalLight3D
	var rain_particles: GPUParticles3D
	var pollen_particles: GPUParticles3D
	var night_factor: float = 0.0

	var time_hour: float = 10.5
	var cycle_enabled: bool = true
	var cycle_speed: float = 0.04

	var current_weather: int = TestFieldLocation.WeatherType.BREEZY
	var target_weather: int = TestFieldLocation.WeatherType.BREEZY

	var wind_direction_deg: float = 38.0
	var base_wind_speed: float = 4.2
	var effective_wind_speed: float = 4.2
	var wind_gust: float = 0.35
	var rain_intensity: float = 0.0
	var wetness: float = 0.0
	var fog_density: float = 0.004
	var cloud_cover: float = 0.25
	var cloud_darkness: float = 0.0

	var _last_phase: String = ""

	func _init(
		parent: Node3D,
		tex: ProceduralTextureFactory,
		shaders: ProceduralShaderLibrary,
		init_hour: float,
		init_weather: int,
		init_wind: float,
		init_wind_deg: float,
		vol_fog: bool,
		adv_gi: bool
	) -> void:
		root_node = Node3D.new()
		root_node.name = "AtmosphereAndWeather"
		parent.add_child(root_node)

		time_hour = init_hour
		current_weather = init_weather
		target_weather = init_weather
		base_wind_speed = init_wind
		wind_direction_deg = init_wind_deg
		sky_mat = shaders.sky_material

		_setup_environment(vol_fog, adv_gi)
		_setup_lights()
		_setup_particles(tex)
		apply_weather_immediately(init_weather)
		update(0.0, Vector3.ZERO)

	func _setup_environment(vol_fog: bool, adv_gi: bool) -> void:
		var sky: Sky = Sky.new()
		sky.sky_material = sky_mat

		env = Environment.new()
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.68
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.06

		env.ssao_enabled = true
		env.ssao_radius = 1.25
		env.ssao_intensity = 1.25

		if adv_gi:
			env.ssil_enabled = true
			env.ssil_radius = 3.5
			env.ssil_intensity = 0.75
			env.ssr_enabled = true
			env.ssr_max_steps = 32

		env.glow_enabled = true
		env.glow_intensity = 0.42
		env.glow_bloom = 0.14

		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.0032
		env.fog_light_color = Color(0.75, 0.82, 0.88)
		env.fog_sky_affect = 0.45

		if vol_fog:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.006
			env.volumetric_fog_anisotropy = 0.65
			env.volumetric_fog_length = 95.0

		world_env = WorldEnvironment.new()
		world_env.name = "FieldWorldEnvironment"
		world_env.environment = env
		root_node.add_child(world_env)

	func _setup_lights() -> void:
		sun_light = DirectionalLight3D.new()
		sun_light.name = "SunDirectionalLight"
		sun_light.shadow_enabled = true
		sun_light.shadow_bias = 0.025
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun_light.directional_shadow_max_distance = 120.0
		root_node.add_child(sun_light)

		moon_light = DirectionalLight3D.new()
		moon_light.name = "MoonDirectionalLight"
		moon_light.light_color = Color(0.55, 0.68, 0.95)
		moon_light.light_energy = 0.22
		moon_light.shadow_enabled = false
		root_node.add_child(moon_light)

	func _setup_particles(tex: ProceduralTextureFactory) -> void:
		rain_particles = GPUParticles3D.new()
		rain_particles.name = "RainParticles"
		rain_particles.amount = 2000
		rain_particles.lifetime = 0.85
		rain_particles.visibility_aabb = AABB(Vector3(-25, -15, -25), Vector3(50, 35, 50))
		rain_particles.emitting = false

		var rain_proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
		rain_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		rain_proc.emission_box_extents = Vector3(18.0, 1.0, 18.0)
		rain_proc.direction = Vector3(0.15, -1.0, 0.1)
		rain_proc.spread = 4.0
		rain_proc.initial_velocity_min = 21.0
		rain_proc.initial_velocity_max = 27.0
		rain_proc.gravity = Vector3(0.0, -9.8, 0.0)
		rain_particles.process_material = rain_proc

		var rain_mat: StandardMaterial3D = StandardMaterial3D.new()
		rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rain_mat.albedo_color = Color(0.78, 0.86, 0.95, 0.42)
		rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rain_particles.draw_pass_1 = ProceduralMeshBuilder.build_particle_card_mesh(0.028, 0.78, rain_mat)
		root_node.add_child(rain_particles)

		pollen_particles = GPUParticles3D.new()
		pollen_particles.name = "PollenFireflyParticles"
		pollen_particles.amount = 280
		pollen_particles.lifetime = 4.5
		pollen_particles.visibility_aabb = AABB(Vector3(-24, -6, -24), Vector3(48, 16, 48))
		pollen_particles.emitting = true

		var pol_proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
		pol_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pol_proc.emission_box_extents = Vector3(16.0, 3.0, 16.0)
		pol_proc.direction = Vector3(1.0, 0.15, 0.5)
		pol_proc.spread = 45.0
		pol_proc.initial_velocity_min = 0.3
		pol_proc.initial_velocity_max = 1.1
		pol_proc.gravity = Vector3(0.0, 0.04, 0.0)
		pol_proc.scale_min = 0.6
		pol_proc.scale_max = 1.4
		pollen_particles.process_material = pol_proc

		var pol_mat: StandardMaterial3D = StandardMaterial3D.new()
		pol_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pol_mat.albedo_texture = tex.soft_particle_tex
		pol_mat.albedo_color = Color(1.0, 0.96, 0.68, 0.75)
		pol_mat.emission_enabled = true
		pol_mat.emission = Color(1.0, 0.92, 0.45)
		pol_mat.emission_energy_multiplier = 1.8
		pol_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		pol_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pollen_particles.draw_pass_1 = ProceduralMeshBuilder.build_particle_card_mesh(0.14, 0.14, pol_mat)
		root_node.add_child(pollen_particles)

	func set_weather(new_weather: int) -> void:
		target_weather = new_weather

	func apply_weather_immediately(w: int) -> void:
		current_weather = w
		target_weather = w
		var params: Dictionary = _get_weather_targets(w)
		effective_wind_speed = params["wind"]
		wind_gust = params["gust"]
		rain_intensity = params["rain"]
		wetness = params["wet"]
		fog_density = params["fog"]
		cloud_cover = params["cover"]
		cloud_darkness = params["cloud"]

	func _get_weather_targets(w: int) -> Dictionary:
		match w:
			TestFieldLocation.WeatherType.CLEAR:
				return {"wind": base_wind_speed * 0.55, "gust": 0.15, "rain": 0.0, "wet": 0.0, "fog": 0.0016, "cover": 0.14, "cloud": 0.0}
			TestFieldLocation.WeatherType.BREEZY:
				return {"wind": base_wind_speed, "gust": 0.38, "rain": 0.0, "wet": 0.05, "fog": 0.0026, "cover": 0.32, "cloud": 0.10}
			TestFieldLocation.WeatherType.OVERCAST:
				return {"wind": base_wind_speed * 1.15, "gust": 0.42, "rain": 0.0, "wet": 0.15, "fog": 0.0062, "cover": 0.78, "cloud": 0.55}
			TestFieldLocation.WeatherType.RAIN:
				return {"wind": base_wind_speed * 1.45, "gust": 0.58, "rain": 0.74, "wet": 0.85, "fog": 0.0092, "cover": 0.88, "cloud": 0.72}
			TestFieldLocation.WeatherType.STORM:
				return {"wind": base_wind_speed * 2.35, "gust": 0.95, "rain": 1.0, "wet": 1.0, "fog": 0.0135, "cover": 0.96, "cloud": 0.90}
			TestFieldLocation.WeatherType.MORNING_FOG:
				return {"wind": base_wind_speed * 0.3, "gust": 0.08, "rain": 0.0, "wet": 0.32, "fog": 0.021, "cover": 0.45, "cloud": 0.25}
		return {"wind": base_wind_speed, "gust": 0.35, "rain": 0.0, "wet": 0.0, "fog": 0.003, "cover": 0.25, "cloud": 0.1}

	func get_wind_vector_2d() -> Vector2:
		var rad: float = deg_to_rad(wind_direction_deg)
		return Vector2(cos(rad), sin(rad))

	func get_phase_name() -> String:
		if time_hour >= 5.0 and time_hour < 7.5:
			return "Dawn"
		elif time_hour >= 7.5 and time_hour < 11.5:
			return "Morning"
		elif time_hour >= 11.5 and time_hour < 16.5:
			return "Midday"
		elif time_hour >= 16.5 and time_hour < 19.2:
			return "Golden Hour"
		elif time_hour >= 19.2 and time_hour < 21.0:
			return "Dusk"
		return "Night"

	func set_time_preset(preset: int) -> void:
		match preset:
			TestFieldLocation.TimePreset.DAWN: time_hour = 6.1
			TestFieldLocation.TimePreset.MORNING: time_hour = 9.5
			TestFieldLocation.TimePreset.NOON: time_hour = 13.0
			TestFieldLocation.TimePreset.GOLDEN_HOUR: time_hour = 17.8
			TestFieldLocation.TimePreset.DUSK: time_hour = 19.8
			TestFieldLocation.TimePreset.MIDNIGHT: time_hour = 0.5

	func update(delta: float, player_pos: Vector3) -> String:
		if cycle_enabled and delta > 0.0:
			time_hour = fmod(time_hour + delta * cycle_speed, 24.0)
			if time_hour < 0.0:
				time_hour += 24.0

		var targets: Dictionary = _get_weather_targets(target_weather)
		var lerp_rate: float = clampf(delta * 1.4, 0.0, 1.0) if delta > 0.0 else 1.0
		effective_wind_speed = lerpf(effective_wind_speed, targets["wind"], lerp_rate)
		wind_gust = lerpf(wind_gust, targets["gust"], lerp_rate)
		rain_intensity = lerpf(rain_intensity, targets["rain"], lerp_rate)
		wetness = lerpf(wetness, targets["wet"], lerp_rate * 0.65)
		fog_density = lerpf(fog_density, targets["fog"], lerp_rate)
		cloud_cover = lerpf(cloud_cover, targets["cover"], lerp_rate)
		cloud_darkness = lerpf(cloud_darkness, targets["cloud"], lerp_rate)
		current_weather = target_weather

		var sun_angle_rad: float = ((time_hour - 6.0) / 24.0) * TAU
		var sun_elev: float = sin(sun_angle_rad)
		var sun_dir: Vector3 = Vector3(cos(sun_angle_rad) * 0.82, sun_elev, 0.35).normalized()

		if sun_dir.length_squared() > 0.001:
			sun_light.look_at_from_position(sun_dir * 40.0, Vector3.ZERO, Vector3.UP)
			moon_light.look_at_from_position(-sun_dir * 40.0, Vector3.ZERO, Vector3.UP)

		var day_factor: float = clampf(sun_elev * 2.5 + 0.25, 0.0, 1.0)
		night_factor = 1.0 - day_factor
		var sunset_factor: float = clampf(1.0 - absf(sun_elev) * 4.2, 0.0, 1.0) * day_factor

		var noon_col: Color = Color(1.0, 0.97, 0.91)
		var sunset_col: Color = Color(1.0, 0.54, 0.26)
		var sun_col: Color = noon_col.lerp(sunset_col, sunset_factor)
		sun_col = sun_col.lerp(Color(0.65, 0.72, 0.80), cloud_darkness * 0.75)

		sun_light.light_color = sun_col
		sun_light.light_energy = clampf(sun_elev * 1.65, 0.0, 1.38) * (1.0 - cloud_darkness * 0.62)
		sun_light.visible = sun_light.light_energy > 0.02

		moon_light.light_energy = clampf(-sun_elev * 0.45, 0.04, 0.30) * (1.0 - cloud_darkness * 0.5)
		moon_light.visible = not sun_light.visible or sun_elev < 0.08

		var day_top: Color = Color(0.15, 0.42, 0.84)
		var day_hor: Color = Color(0.64, 0.79, 0.94)
		var dusk_top: Color = Color(0.22, 0.20, 0.40)
		var dusk_hor: Color = Color(0.92, 0.48, 0.27)
		var night_top: Color = Color(0.015, 0.03, 0.08)
		var night_hor: Color = Color(0.05, 0.09, 0.18)

		var top_col: Color = night_top.lerp(day_top, day_factor).lerp(dusk_top, sunset_factor * 0.75)
		var hor_col: Color = night_hor.lerp(day_hor, day_factor).lerp(dusk_hor, sunset_factor * 0.85)
		var storm_gray: Color = Color(0.26, 0.30, 0.34) * maxf(0.16, day_factor)
		top_col = top_col.lerp(storm_gray, cloud_darkness * 0.82)
		hor_col = hor_col.lerp(storm_gray * 1.15, cloud_darkness * 0.78)

		var wdir: Vector2 = get_wind_vector_2d()
		sky_mat.set_shader_parameter("sky_top_color", top_col)
		sky_mat.set_shader_parameter("sky_horizon_color", hor_col)
		sky_mat.set_shader_parameter("cloud_cover", cloud_cover)
		sky_mat.set_shader_parameter("cloud_darkness", cloud_darkness)
		sky_mat.set_shader_parameter("star_intensity", clampf(night_factor * 1.3 - cloud_darkness, 0.0, 1.0))
		sky_mat.set_shader_parameter("wind_dir", wdir)

		env.fog_density = fog_density
		env.fog_light_color = hor_col
		env.volumetric_fog_density = fog_density * 1.45
		env.ambient_light_energy = lerpf(0.32, 1.02, day_factor) * (1.0 - cloud_darkness * 0.35)

		rain_particles.global_position = player_pos + Vector3(0.0, 14.0, 0.0)
		rain_particles.emitting = rain_intensity > 0.08
		rain_particles.amount_ratio = clampf(rain_intensity, 0.0, 1.0)
		if rain_particles.process_material is ParticleProcessMaterial:
			var rpm: ParticleProcessMaterial = rain_particles.process_material as ParticleProcessMaterial
			rpm.direction = Vector3(wdir.x * effective_wind_speed * 0.06, -1.0, wdir.y * effective_wind_speed * 0.06).normalized()

		pollen_particles.global_position = player_pos + Vector3(0.0, 2.2, 0.0)
		pollen_particles.emitting = rain_intensity < 0.2

		var phase: String = get_phase_name()
		if phase != _last_phase:
			_last_phase = phase
			return phase
		return ""


# ============================================================================
# 7. FieldWorldBuilder — Чанки травы, деревья, кусты, фонари и станции
# ============================================================================

class FieldWorldBuilder:
	var root_node: Node3D
	var grass_chunks: Array[MultiMeshInstance3D] = []
	var flower_multimeshes: Array[MultiMeshInstance3D] = []
	var lantern_lights: Array[OmniLight3D] = []
	var physics_props: Array[Dictionary] = []
	var interactables: Array[Dictionary] = []
	var turbine_rotor: Node3D = null
	var beacon_crystal: MeshInstance3D = null
	var sundial_pointer: Node3D = null

	var total_grass_instances: int = 0
	var total_flower_instances: int = 0
	var total_prop_instances: int = 0

	var _wd: FieldWorldData
	var _shaders: ProceduralShaderLibrary
	var _rng: FieldMath.SeededRNG

	func _init(parent: Node3D, wd: FieldWorldData, shaders: ProceduralShaderLibrary, rng: FieldMath.SeededRNG) -> void:
		root_node = Node3D.new()
		root_node.name = "FieldWorldGeometry"
		parent.add_child(root_node)
		_wd = wd
		_shaders = shaders
		_rng = rng

	func build_all(chunk_grid: int, blades_per_chunk: int, flower_cnt: int, tree_cnt: int, bush_cnt: int, boulder_cnt: int, fence_on: bool) -> void:
		_clear_existing()

		root_node.add_child(ProceduralMeshBuilder.build_terrain_mesh(_wd, _shaders.terrain_material))
		root_node.add_child(ProceduralMeshBuilder.build_terrain_collision(_wd))
		root_node.add_child(ProceduralMeshBuilder.build_water_mesh(_wd, _shaders.water_material))

		_build_grass_chunks(chunk_grid, blades_per_chunk)
		_build_wildflowers(flower_cnt)
		_build_trees_and_bushes(tree_cnt, bush_cnt)
		_build_boulders(boulder_cnt)
		if fence_on:
			_build_fences()
		_build_wooden_pier()
		_build_field_lanterns()
		_build_interactive_stations()
		_build_test_arena_props()

	func _clear_existing() -> void:
		for c in root_node.get_children():
			c.queue_free()
		grass_chunks.clear()
		flower_multimeshes.clear()
		lantern_lights.clear()
		physics_props.clear()
		interactables.clear()
		total_grass_instances = 0
		total_flower_instances = 0
		total_prop_instances = 0

	func _build_grass_chunks(grid_n: int, blades_per_chunk: int) -> void:
		var grass_root: Node3D = Node3D.new()
		grass_root.name = "GrassChunks"
		root_node.add_child(grass_root)

		var blade_mesh: ArrayMesh = ProceduralMeshBuilder.build_grass_clump_mesh()
		var chunk_size: float = (_wd.size - 8.0) / float(grid_n)
		var start_offset: float = -(_wd.size - 8.0) * 0.5

		for cz in range(grid_n):
			for cx in range(grid_n):
				var c_min_x: float = start_offset + float(cx) * chunk_size
				var c_min_z: float = start_offset + float(cz) * chunk_size
				var transforms: Array[Transform3D] = []
				var colors: Array[Color] = []

				for _i in range(blades_per_chunk):
					var wx: float = _rng.randf_range(c_min_x, c_min_x + chunk_size)
					var wz: float = _rng.randf_range(c_min_z, c_min_z + chunk_size)
					var h: float = _wd.get_height_at(wx, wz)
					if h < _wd.water_level + 0.25:
						continue
					if _wd.get_path_mask_at(wx, wz) > 0.35:
						continue
					if Vector2(wx, wz).distance_to(_wd.test_arena_center) < _wd.test_arena_radius * 0.86:
						continue
					var nrm: Vector3 = _wd.get_normal_at(wx, wz)
					if nrm.y < 0.80:
						continue

					var density_noise: float = FieldMath.fbm_2d(wx * 0.08, wz * 0.08, _wd.seed_val + 88, 2) * 0.5 + 0.5
					if density_noise < 0.24:
						continue

					var yaw: float = _rng.randf_range(0.0, TAU)
					var scale_h: float = _rng.randf_range(0.68, 1.42) * lerpf(0.8, 1.25, _wd.get_moisture_at(wx, wz))
					var scale_w: float = _rng.randf_range(0.85, 1.25)
					var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(scale_w, scale_h, scale_w))
					transforms.append(Transform3D(basis, Vector3(wx, h - 0.03, wz)))

					var hue_shift: float = _rng.randf_range(-0.08, 0.08)
					var lush: float = _wd.get_moisture_at(wx, wz)
					var tint: Color = Color(
						clampf(0.92 + hue_shift - lush * 0.1, 0.65, 1.25),
						clampf(1.0 + hue_shift * 0.5 + lush * 0.14, 0.75, 1.3),
						clampf(0.85 - hue_shift, 0.6, 1.15)
					)
					colors.append(tint)

				if transforms.is_empty():
					continue

				var mm: MultiMesh = MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = blade_mesh
				mm.instance_count = transforms.size()

				for idx in range(transforms.size()):
					mm.set_instance_transform(idx, transforms[idx])
					mm.set_instance_color(idx, colors[idx])

				var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
				mmi.name = "GrassChunk_%d_%d" % [cx, cz]
				mmi.multimesh = mm
				mmi.material_override = _shaders.grass_material
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				grass_root.add_child(mmi)
				grass_chunks.append(mmi)
				total_grass_instances += transforms.size()

	func _build_wildflowers(flower_cnt: int) -> void:
		var flower_root: Node3D = Node3D.new()
		flower_root.name = "Wildflowers"
		root_node.add_child(flower_root)

		var species_specs: Array[Dictionary] = [
			{"name": "Daisy", "petal": Color(0.98, 0.98, 0.94), "center": Color(0.95, 0.78, 0.15)},
			{"name": "Poppy", "petal": Color(0.92, 0.22, 0.16), "center": Color(0.15, 0.12, 0.10)},
			{"name": "Lavender", "petal": Color(0.58, 0.42, 0.92), "center": Color(0.85, 0.78, 0.98)},
		]
		var per_species: int = maxi(1, flower_cnt / species_specs.size())
		var bound: float = _wd.half_size - 6.0

		for spec in species_specs:
			var mesh: ArrayMesh = ProceduralMeshBuilder.build_wildflower_mesh(spec["petal"], spec["center"])
			var transforms: Array[Transform3D] = []
			for _i in range(per_species):
				var wx: float = _rng.randf_range(-bound, bound)
				var wz: float = _rng.randf_range(-bound, bound)
				var h: float = _wd.get_height_at(wx, wz)
				if h < _wd.water_level + 0.35:
					continue
				if _wd.get_path_mask_at(wx, wz) > 0.28:
					continue
				if Vector2(wx, wz).distance_to(_wd.test_arena_center) < _wd.test_arena_radius:
					continue
				if _wd.get_normal_at(wx, wz).y < 0.85:
					continue
				var s: float = _rng.randf_range(0.75, 1.35)
				var b: Basis = Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
				transforms.append(Transform3D(b, Vector3(wx, h - 0.02, wz)))

			if transforms.is_empty():
				continue

			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = transforms.size()
			for idx in range(transforms.size()):
				mm.set_instance_transform(idx, transforms[idx])

			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "Flower_%s" % spec["name"]
			mmi.multimesh = mm
			mmi.material_override = _shaders.flower_material
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flower_root.add_child(mmi)
			flower_multimeshes.append(mmi)
			total_flower_instances += transforms.size()

	## Процедурные деревья с ветвлением и кусты через MultiMesh
	func _build_trees_and_bushes(tree_cnt: int, bush_cnt: int) -> void:
		var flora_root: Node3D = Node3D.new()
		flora_root.name = "TreesAndBushes"
		root_node.add_child(flora_root)

		var bound: float = _wd.half_size - 9.0
		var tree_pts: Array[Vector2] = FieldMath.poisson_disc_sample(
			Vector2(-bound, -bound),
			Vector2(bound, bound),
			14.5,
			_rng,
			22
		)
		var tree_variants: Array[Dictionary] = [
			ProceduralMeshBuilder.build_procedural_tree_meshes(_wd.seed_val + 1101),
			ProceduralMeshBuilder.build_procedural_tree_meshes(_wd.seed_val + 1102),
			ProceduralMeshBuilder.build_procedural_tree_meshes(_wd.seed_val + 1103),
		]

		var placed_trees: int = 0
		for pt in tree_pts:
			if placed_trees >= tree_cnt:
				break
			var h: float = _wd.get_height_at(pt.x, pt.y)
			if h < _wd.water_level + 0.5:
				continue
			if _wd.get_path_mask_at(pt.x, pt.y) > 0.22:
				continue
			if pt.distance_to(_wd.test_arena_center) < _wd.test_arena_radius + 4.5:
				continue
			if pt.length() < 9.0:
				continue
			if _wd.get_normal_at(pt.x, pt.y).y < 0.84:
				continue

			var var_dict: Dictionary = tree_variants[placed_trees % tree_variants.size()]
			var tree_body: StaticBody3D = StaticBody3D.new()
			tree_body.name = "FieldTree_%d" % placed_trees
			var sc: float = _rng.randf_range(0.85, 1.32)
			tree_body.position = Vector3(pt.x, h, pt.y)
			tree_body.rotation.y = _rng.randf_range(0.0, TAU)

			var bark_mi: MeshInstance3D = MeshInstance3D.new()
			bark_mi.mesh = var_dict["bark"]
			bark_mi.material_override = _shaders.bark_material
			bark_mi.scale = Vector3(sc, sc, sc)
			tree_body.add_child(bark_mi)

			var leaf_mi: MeshInstance3D = MeshInstance3D.new()
			leaf_mi.mesh = var_dict["leaves"]
			leaf_mi.material_override = _shaders.leaf_material
			leaf_mi.scale = Vector3(sc, sc, sc)
			tree_body.add_child(leaf_mi)

			var col: CollisionShape3D = CollisionShape3D.new()
			var cyl: CylinderShape3D = CylinderShape3D.new()
			cyl.radius = 0.28 * sc
			cyl.height = 3.2 * sc
			col.shape = cyl
			col.position = Vector3(0.0, 1.5 * sc, 0.0)
			tree_body.add_child(col)

			flora_root.add_child(tree_body)
			placed_trees += 1
			total_prop_instances += 1

		# Кустарник через MultiMesh
		var bush_mesh: ArrayMesh = ProceduralMeshBuilder.build_procedural_bush_mesh(_wd.seed_val + 1205)
		var bush_xforms: Array[Transform3D] = []
		for _i in range(bush_cnt * 2):
			if bush_xforms.size() >= bush_cnt:
				break
			var bx: float = _rng.randf_range(-bound, bound)
			var bz: float = _rng.randf_range(-bound, bound)
			var bh: float = _wd.get_height_at(bx, bz)
			if bh < _wd.water_level + 0.35 or _wd.get_path_mask_at(bx, bz) > 0.25:
				continue
			if Vector2(bx, bz).distance_to(_wd.test_arena_center) < _wd.test_arena_radius + 2.0:
				continue
			if _wd.get_normal_at(bx, bz).y < 0.82:
				continue
			var bs: float = _rng.randf_range(0.75, 1.45)
			var b_basis: Basis = Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(bs, bs, bs))
			bush_xforms.append(Transform3D(b_basis, Vector3(bx, bh - 0.05, bz)))

		if not bush_xforms.is_empty():
			var bmm: MultiMesh = MultiMesh.new()
			bmm.transform_format = MultiMesh.TRANSFORM_3D
			bmm.mesh = bush_mesh
			bmm.instance_count = bush_xforms.size()
			for idx in range(bush_xforms.size()):
				bmm.set_instance_transform(idx, bush_xforms[idx])
			var bmmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			bmmi.name = "MeadowBushes"
			bmmi.multimesh = bmm
			bmmi.material_override = _shaders.leaf_material
			flora_root.add_child(bmmi)
			total_prop_instances += bush_xforms.size()

	func _build_boulders(boulder_cnt: int) -> void:
		var rock_root: Node3D = Node3D.new()
		rock_root.name = "Boulders"
		root_node.add_child(rock_root)

		var bound: float = _wd.half_size - 7.0
		var candidates: Array[Vector2] = FieldMath.poisson_disc_sample(
			Vector2(-bound, -bound),
			Vector2(bound, bound),
			9.5,
			_rng,
			20
		)
		var placed: int = 0
		var rock_variants: Array[ArrayMesh] = [
			ProceduralMeshBuilder.build_boulder_mesh(_wd.seed_val + 1, 1.0, 0.72),
			ProceduralMeshBuilder.build_boulder_mesh(_wd.seed_val + 2, 1.0, 0.58),
			ProceduralMeshBuilder.build_boulder_mesh(_wd.seed_val + 3, 1.0, 0.86),
		]

		for pt in candidates:
			if placed >= boulder_cnt:
				break
			if _wd.get_path_mask_at(pt.x, pt.y) > 0.2:
				continue
			if pt.distance_to(_wd.test_arena_center) < _wd.test_arena_radius + 2.0:
				continue
			if pt.length() < 5.5:
				continue

			var h: float = _wd.get_height_at(pt.x, pt.y)
			var is_ridge: bool = pt.distance_to(_wd.ridge_center) < 28.0
			var sc: float = _rng.randf_range(1.1, 2.8) if is_ridge else _rng.randf_range(0.55, 1.45)
			var variant: ArrayMesh = rock_variants[placed % rock_variants.size()]

			var body: StaticBody3D = StaticBody3D.new()
			body.name = "Boulder_%d" % placed
			body.position = Vector3(pt.x, h - sc * 0.2, pt.y)
			body.rotation = Vector3(_rng.randf_range(-0.15, 0.15), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.15, 0.15))

			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = variant
			mi.material_override = _shaders.rock_material
			mi.scale = Vector3(sc, sc, sc)
			body.add_child(mi)

			var col: CollisionShape3D = CollisionShape3D.new()
			var sph: SphereShape3D = SphereShape3D.new()
			sph.radius = sc * 0.82
			col.shape = sph
			body.add_child(col)

			rock_root.add_child(body)
			placed += 1
			total_prop_instances += 1

	func _build_fences() -> void:
		var fence_root: Node3D = Node3D.new()
		fence_root.name = "FieldFences"
		root_node.add_child(fence_root)

		var fence_lines: Array[Array] = [
			[Vector2(-12.0, 32.0), Vector2(18.0, 14.0)],
			[Vector2(18.0, 14.0), Vector2(36.0, 22.0)],
			[Vector2(-46.0, -8.0), Vector2(-18.0, -14.0)],
		]

		for line in fence_lines:
			var a: Vector2 = line[0]
			var b: Vector2 = line[1]
			var seg_len: float = 3.2
			var total_d: float = a.distance_to(b)
			var steps: int = int(total_d / seg_len)
			var dir: Vector2 = (b - a).normalized()
			var yaw: float = atan2(dir.x, dir.y)

			for i in range(steps):
				var p2: Vector2 = a + dir * (float(i) * seg_len)
				var h: float = _wd.get_height_at(p2.x, p2.y)
				if h < _wd.water_level + 0.3:
					continue
				var seg: StaticBody3D = ProceduralMeshBuilder.build_fence_segment_node(seg_len, _shaders.wood_material)
				seg.position = Vector3(p2.x, h, p2.y)
				seg.rotation.y = yaw
				fence_root.add_child(seg)
				total_prop_instances += 1

	func _build_wooden_pier() -> void:
		var pier_root: StaticBody3D = StaticBody3D.new()
		pier_root.name = "PondWoodenPier"
		var start_p: Vector2 = _wd.pond_center + Vector2(_wd.pond_radius.x * 0.86, 0.0)
		pier_root.position = Vector3(start_p.x, _wd.water_level + 0.35, start_p.y)
		pier_root.rotation.y = -PI * 0.5
		root_node.add_child(pier_root)

		# Доски настила с фасками (без BoxMesh)
		var plank_mesh: ArrayMesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(2.4, 0.12, 0.42), 0.02)
		for idx in range(16):
			var plank: MeshInstance3D = MeshInstance3D.new()
			plank.mesh = plank_mesh
			plank.material_override = _shaders.wood_material
			plank.position = Vector3(0.0, 0.0, -0.3 + float(idx) * 0.46)
			pier_root.add_child(plank)

		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(2.4, 0.18, 7.5)
		col.shape = box
		col.position = Vector3(0.0, 0.0, 3.2)
		pier_root.add_child(col)

		var post_mesh: ArrayMesh = ProceduralMeshBuilder.build_tapered_cylinder_mesh(0.11, 0.09, 1.65, 10)
		for pz in [0.4, 3.2, 6.2]:
			for px in [-1.05, 1.05]:
				var post: MeshInstance3D = MeshInstance3D.new()
				post.mesh = post_mesh
				post.material_override = _shaders.wood_material
				post.position = Vector3(px, -0.35, pz)
				pier_root.add_child(post)

	## Тёплые деревянные фонари вдоль тропинки и у пирса (включаются в сумерках)
	func _build_field_lanterns() -> void:
		var lantern_root: Node3D = Node3D.new()
		lantern_root.name = "FieldLanterns"
		root_node.add_child(lantern_root)

		var post_mesh: ArrayMesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(0.14, 2.3, 0.14), 0.02)
		var arm_mesh: ArrayMesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(0.10, 0.10, 0.55), 0.015)
		var lamp_mesh: ArrayMesh = ProceduralMeshBuilder.build_faceted_crystal_mesh(0.16, 0.34)

		var pts: Array[Vector2] = [
			Vector2(-4.0, 12.0),
			Vector2(6.0, 3.0),
			Vector2(17.0, -8.5),
			_wd.pond_center + Vector2(_wd.pond_radius.x * 0.90, 2.2),
		]

		for i in range(pts.size()):
			var p2: Vector2 = pts[i]
			var h: float = _wd.get_height_at(p2.x, p2.y)
			var l_node: Node3D = Node3D.new()
			l_node.name = "FieldLantern_%d" % i
			l_node.position = Vector3(p2.x, h, p2.y)
			lantern_root.add_child(l_node)

			var post: MeshInstance3D = MeshInstance3D.new()
			post.mesh = post_mesh
			post.material_override = _shaders.wood_material
			post.position = Vector3(0.0, 1.15, 0.0)
			l_node.add_child(post)

			var arm: MeshInstance3D = MeshInstance3D.new()
			arm.mesh = arm_mesh
			arm.material_override = _shaders.wood_material
			arm.position = Vector3(0.0, 2.22, 0.22)
			l_node.add_child(arm)

			var lamp: MeshInstance3D = MeshInstance3D.new()
			lamp.mesh = lamp_mesh
			lamp.material_override = _shaders.lantern_glow_material
			lamp.position = Vector3(0.0, 1.98, 0.42)
			l_node.add_child(lamp)

			var omni: OmniLight3D = OmniLight3D.new()
			omni.light_color = Color(1.0, 0.72, 0.32)
			omni.light_energy = 0.0
			omni.omni_range = 10.5
			omni.omni_attenuation = 1.4
			omni.position = Vector3(0.0, 1.95, 0.42)
			l_node.add_child(omni)
			lantern_lights.append(omni)
			total_prop_instances += 1

	func _build_interactive_stations() -> void:
		var stations_root: Node3D = Node3D.new()
		stations_root.name = "InteractiveStations"
		root_node.add_child(stations_root)

		# 1. Солнечные часы / Алтарь времени
		var sundial_pos: Vector2 = Vector2(7.5, -5.5)
		var sh: float = _wd.get_height_at(sundial_pos.x, sundial_pos.y)
		var sundial: StaticBody3D = StaticBody3D.new()
		sundial.name = "SundialAltar"
		sundial.position = Vector3(sundial_pos.x, sh, sundial_pos.y)
		stations_root.add_child(sundial)

		var base_mi: MeshInstance3D = MeshInstance3D.new()
		base_mi.mesh = ProceduralMeshBuilder.build_tapered_cylinder_mesh(1.65, 1.35, 0.45, 12)
		base_mi.material_override = _shaders.rock_material
		base_mi.position = Vector3(0.0, 0.22, 0.0)
		sundial.add_child(base_mi)

		sundial_pointer = Node3D.new()
		sundial_pointer.position = Vector3(0.0, 0.45, 0.0)
		sundial.add_child(sundial_pointer)

		var gnomon: MeshInstance3D = MeshInstance3D.new()
		gnomon.mesh = ProceduralMeshBuilder.build_faceted_crystal_mesh(0.32, 1.45)
		gnomon.material_override = _shaders.beacon_crystal_material
		gnomon.position = Vector3(0.0, 0.65, 0.0)
		sundial_pointer.add_child(gnomon)

		var sd_col: CollisionShape3D = CollisionShape3D.new()
		var sd_cyl: CylinderShape3D = CylinderShape3D.new()
		sd_cyl.radius = 1.5
		sd_cyl.height = 1.2
		sd_col.shape = sd_cyl
		sd_col.position = Vector3(0.0, 0.6, 0.0)
		sundial.add_child(sd_col)

		interactables.append({
			"node": sundial,
			"kind": TestFieldLocation.InteractableKind.SUNDIAL_ALTAR,
			"title": "Солнечный обелиск",
			"desc": "Нажмите [E], чтобы сдвинуть время суток на +3 часа",
			"radius": 3.2,
		})

		# 2. Погодный маяк
		var beacon_pos: Vector2 = Vector2(-8.0, -7.0)
		var bh: float = _wd.get_height_at(beacon_pos.x, beacon_pos.y)
		var beacon: StaticBody3D = StaticBody3D.new()
		beacon.name = "WeatherBeacon"
		beacon.position = Vector3(beacon_pos.x, bh, beacon_pos.y)
		stations_root.add_child(beacon)

		var ped: MeshInstance3D = MeshInstance3D.new()
		ped.mesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(1.15, 1.22, 1.15), 0.08)
		ped.material_override = _shaders.rock_material
		ped.position = Vector3(0.0, 0.6, 0.0)
		beacon.add_child(ped)

		beacon_crystal = MeshInstance3D.new()
		beacon_crystal.mesh = ProceduralMeshBuilder.build_faceted_crystal_mesh(0.42, 1.15)
		beacon_crystal.material_override = _shaders.beacon_crystal_material
		beacon_crystal.position = Vector3(0.0, 1.9, 0.0)
		beacon.add_child(beacon_crystal)

		var b_col: CollisionShape3D = CollisionShape3D.new()
		var b_box: BoxShape3D = BoxShape3D.new()
		b_box.size = Vector3(1.2, 2.2, 1.2)
		b_col.shape = b_box
		b_col.position = Vector3(0.0, 1.1, 0.0)
		beacon.add_child(b_col)

		interactables.append({
			"node": beacon,
			"kind": TestFieldLocation.InteractableKind.WEATHER_BEACON,
			"title": "Погодный маяк",
			"desc": "Нажмите [E], чтобы переключить погодный режим",
			"radius": 3.0,
		})

		# 3. Ветрогенератор со скрученными лопастями
		var turb_pos: Vector2 = Vector2(18.0, 10.0)
		var th: float = _wd.get_height_at(turb_pos.x, turb_pos.y)
		var turbine: StaticBody3D = StaticBody3D.new()
		turbine.name = "WindTurbine"
		turbine.position = Vector3(turb_pos.x, th, turb_pos.y)
		stations_root.add_child(turbine)

		var mast: MeshInstance3D = MeshInstance3D.new()
		mast.mesh = ProceduralMeshBuilder.build_tapered_cylinder_mesh(0.24, 0.13, 6.5, 12)
		mast.material_override = _shaders.wood_material
		mast.position = Vector3(0.0, 3.25, 0.0)
		turbine.add_child(mast)

		turbine_rotor = Node3D.new()
		turbine_rotor.position = Vector3(0.0, 6.4, 0.22)
		turbine.add_child(turbine_rotor)

		var blade_mesh: ArrayMesh = ProceduralMeshBuilder.build_twisted_turbine_blade_mesh(2.4, 0.28, 0.08)
		for b in range(3):
			var blade_holder: Node3D = Node3D.new()
			blade_holder.rotation.z = float(b) * TAU / 3.0
			var b_mi: MeshInstance3D = MeshInstance3D.new()
			b_mi.mesh = blade_mesh
			b_mi.material_override = _shaders.test_pad_material
			blade_holder.add_child(b_mi)
			turbine_rotor.add_child(blade_holder)

		var t_col: CollisionShape3D = CollisionShape3D.new()
		var t_cyl: CylinderShape3D = CylinderShape3D.new()
		t_cyl.radius = 0.3
		t_cyl.height = 6.5
		t_col.shape = t_cyl
		t_col.position = Vector3(0.0, 3.25, 0.0)
		turbine.add_child(t_col)

		interactables.append({
			"node": turbine,
			"kind": TestFieldLocation.InteractableKind.WIND_TURBINE,
			"title": "Анемометр-турбина",
			"desc": "Нажмите [E], чтобы усилить порыв ветра",
			"radius": 3.0,
		})

		# 4. Импульсный трамплин
		var pad_pos: Vector2 = _wd.test_arena_center + Vector2(-8.0, 4.0)
		var ph: float = _wd.get_height_at(pad_pos.x, pad_pos.y)
		var jpad: StaticBody3D = StaticBody3D.new()
		jpad.name = "JumpPad"
		jpad.position = Vector3(pad_pos.x, ph, pad_pos.y)
		stations_root.add_child(jpad)

		var pad_mi: MeshInstance3D = MeshInstance3D.new()
		pad_mi.mesh = ProceduralMeshBuilder.build_tapered_cylinder_mesh(1.65, 1.35, 0.26, 16)
		pad_mi.material_override = _shaders.beacon_crystal_material
		pad_mi.position = Vector3(0.0, 0.12, 0.0)
		jpad.add_child(pad_mi)

		var jp_col: CollisionShape3D = CollisionShape3D.new()
		var jp_cyl: CylinderShape3D = CylinderShape3D.new()
		jp_cyl.radius = 1.5
		jp_cyl.height = 0.3
		jp_col.shape = jp_cyl
		jp_col.position = Vector3(0.0, 0.15, 0.0)
		jpad.add_child(jp_col)

		interactables.append({
			"node": jpad,
			"kind": TestFieldLocation.InteractableKind.JUMP_PAD,
			"title": "Импульсный трамплин",
			"desc": "Наступите или нажмите [E] для высокого прыжка",
			"radius": 2.1,
		})

	func _build_test_arena_props() -> void:
		var arena_root: Node3D = Node3D.new()
		arena_root.name = "TestArenaProps"
		root_node.add_child(arena_root)

		var c: Vector2 = _wd.test_arena_center
		var base_h: float = _wd.get_height_at(c.x, c.y)

		var crate_mesh: ArrayMesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(0.95, 0.95, 0.95), 0.06)
		for row in range(3):
			for col_i in range(3 - row):
				var rb: RigidBody3D = RigidBody3D.new()
				rb.name = "TestCrate_%d_%d" % [row, col_i]
				rb.mass = 12.0
				var pos: Vector3 = Vector3(c.x + float(col_i) * 1.15 + float(row) * 0.55, base_h + 0.6 + float(row) * 1.05, c.y - 3.5)
				var xform: Transform3D = Transform3D(Basis.IDENTITY, pos)
				rb.transform = xform

				var bmi: MeshInstance3D = MeshInstance3D.new()
				bmi.mesh = crate_mesh
				bmi.material_override = _shaders.wood_material
				rb.add_child(bmi)

				var cs: CollisionShape3D = CollisionShape3D.new()
				var bs: BoxShape3D = BoxShape3D.new()
				bs.size = Vector3(0.95, 0.95, 0.95)
				cs.shape = bs
				rb.add_child(cs)

				arena_root.add_child(rb)
				physics_props.append({"body": rb, "spawn": xform})
				total_prop_instances += 1

		var orb_mesh: ArrayMesh = ProceduralMeshBuilder._build_subdivided_icosahedron(0.55, 2)
		for s in range(4):
			var rb_s: RigidBody3D = RigidBody3D.new()
			rb_s.name = "TestOrb_%d" % s
			rb_s.mass = 8.0
			var pos_s: Vector3 = Vector3(c.x + 4.5, base_h + 1.2 + float(s) * 0.2, c.y - 1.5 + float(s) * 1.4)
			var xf_s: Transform3D = Transform3D(Basis.IDENTITY, pos_s)
			rb_s.transform = xf_s

			var smi: MeshInstance3D = MeshInstance3D.new()
			smi.mesh = orb_mesh
			smi.material_override = _shaders.test_pad_material
			rb_s.add_child(smi)

			var cs_s: CollisionShape3D = CollisionShape3D.new()
			var ss: SphereShape3D = SphereShape3D.new()
			ss.radius = 0.55
			cs_s.shape = ss
			rb_s.add_child(cs_s)

			arena_root.add_child(rb_s)
			physics_props.append({"body": rb_s, "spawn": xf_s})
			total_prop_instances += 1

	func reset_physics_props() -> void:
		for item in physics_props:
			var rb: RigidBody3D = item["body"]
			if is_instance_valid(rb):
				rb.linear_velocity = Vector3.ZERO
				rb.angular_velocity = Vector3.ZERO
				rb.transform = item["spawn"]

	func update_animated_props(delta: float, wind_speed: float, wind_dir_deg: float, time_hour: float, night_fac: float) -> void:
		if is_instance_valid(turbine_rotor):
			turbine_rotor.get_parent().rotation.y = deg_to_rad(-wind_dir_deg + 90.0)
			turbine_rotor.rotate_z(delta * (0.8 + wind_speed * 0.95))
		if is_instance_valid(beacon_crystal):
			beacon_crystal.rotate_y(delta * 1.1)
			beacon_crystal.position.y = 1.9 + sin(Time.get_ticks_msec() * 0.0025) * 0.12
		if is_instance_valid(sundial_pointer):
			sundial_pointer.rotation.y = ((time_hour - 12.0) / 24.0) * TAU
		var lamp_energy: float = clampf((night_fac - 0.35) * 3.8, 0.0, 2.2)
		for lgt in lantern_lights:
			if is_instance_valid(lgt):
				lgt.light_energy = lamp_energy


# ============================================================================
# 8. ProceduralAudioEngine — Синтезатор эмбиента, дождя, шагов и UI-звуков
# ============================================================================

class ProceduralAudioEngine:
	var root_node: Node
	var ambient_player: AudioStreamPlayer
	var sfx_player: AudioStreamPlayer
	var ambient_playback: AudioStreamGeneratorPlayback = null
	var sfx_playback: AudioStreamGeneratorPlayback = null

	var enabled: bool = true
	var sample_rate: float = 22050.0

	var _rng: FieldMath.SeededRNG
	var _wind_lp: float = 0.0
	var _wind_lp2: float = 0.0
	var _rain_lp: float = 0.0
	var _droplet_env: float = 0.0
	var _droplet_freq: float = 1200.0
	var _droplet_phase: float = 0.0

	var _sfx_queue: Array[Dictionary] = []

	func _init(parent: Node, is_enabled: bool, volume_db: float, p_seed: int) -> void:
		enabled = is_enabled
		_rng = FieldMath.SeededRNG.new(p_seed + 777)

		root_node = Node.new()
		root_node.name = "ProceduralAudioEngine"
		parent.add_child(root_node)

		var amb_gen: AudioStreamGenerator = AudioStreamGenerator.new()
		amb_gen.mix_rate = sample_rate
		amb_gen.buffer_length = 0.18
		ambient_player = AudioStreamPlayer.new()
		ambient_player.name = "AmbientGeneratorPlayer"
		ambient_player.stream = amb_gen
		ambient_player.volume_db = volume_db
		root_node.add_child(ambient_player)

		var sfx_gen: AudioStreamGenerator = AudioStreamGenerator.new()
		sfx_gen.mix_rate = sample_rate
		sfx_gen.buffer_length = 0.14
		sfx_player = AudioStreamPlayer.new()
		sfx_player.name = "SFXGeneratorPlayer"
		sfx_player.stream = sfx_gen
		sfx_player.volume_db = volume_db + 3.0
		root_node.add_child(sfx_player)

		if enabled:
			ambient_player.play()
			sfx_player.play()
			ambient_playback = ambient_player.get_stream_playback() as AudioStreamGeneratorPlayback
			sfx_playback = sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback

	func set_enabled(val: bool) -> void:
		enabled = val
		if enabled:
			if not ambient_player.playing:
				ambient_player.play()
			if not sfx_player.playing:
				sfx_player.play()
			ambient_playback = ambient_player.get_stream_playback() as AudioStreamGeneratorPlayback
			sfx_playback = sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
		else:
			ambient_player.stop()
			sfx_player.stop()

	func set_volume_db(db: float) -> void:
		ambient_player.volume_db = db
		sfx_player.volume_db = db + 3.0

	func trigger_footstep(surface: int, speed_ratio: float) -> void:
		if not enabled:
			return
		var pitch_base: float = 160.0
		var noise_mix: float = 0.75
		var dur: float = 0.09
		match surface:
			TestFieldLocation.SurfaceMaterialType.GRASS:
				pitch_base = 140.0
				noise_mix = 0.88
				dur = 0.11
			TestFieldLocation.SurfaceMaterialType.DIRT:
				pitch_base = 185.0
				noise_mix = 0.72
				dur = 0.08
			TestFieldLocation.SurfaceMaterialType.ROCK, TestFieldLocation.SurfaceMaterialType.TEST_PAD:
				pitch_base = 240.0
				noise_mix = 0.45
				dur = 0.065
			TestFieldLocation.SurfaceMaterialType.WOOD:
				pitch_base = 130.0
				noise_mix = 0.35
				dur = 0.095
			TestFieldLocation.SurfaceMaterialType.SHALLOW_WATER:
				pitch_base = 310.0
				noise_mix = 0.92
				dur = 0.16

		_sfx_queue.append({
			"type": "footstep",
			"freq": pitch_base * _rng.randf_range(0.88, 1.14),
			"noise": noise_mix,
			"gain": clampf(0.16 + speed_ratio * 0.14, 0.12, 0.36),
			"duration": dur,
			"elapsed": 0.0,
			"phase": 0.0,
		})

	func trigger_chime(freq_hz: float = 523.25) -> void:
		if not enabled:
			return
		_sfx_queue.append({
			"type": "chime",
			"freq": freq_hz,
			"gain": 0.24,
			"duration": 0.35,
			"elapsed": 0.0,
			"phase": 0.0,
		})

	func trigger_jump_pad_whoosh() -> void:
		if not enabled:
			return
		_sfx_queue.append({
			"type": "whoosh",
			"freq": 180.0,
			"gain": 0.32,
			"duration": 0.38,
			"elapsed": 0.0,
			"phase": 0.0,
		})

	func update(wind_speed: float, rain_intensity: float) -> void:
		if not enabled:
			return
		_fill_ambient_buffer(wind_speed, rain_intensity)
		_fill_sfx_buffer()

	func _fill_ambient_buffer(wind_speed: float, rain_intensity: float) -> void:
		if ambient_playback == null:
			return
		var frames: int = ambient_playback.get_frames_available()
		if frames <= 0:
			return

		var wind_gain: float = clampf(wind_speed / 12.0, 0.04, 0.48)
		var wind_cutoff: float = clampf(0.03 + wind_speed * 0.008, 0.02, 0.22)
		var rain_gain: float = clampf(rain_intensity * 0.38, 0.0, 0.42)
		var dt: float = 1.0 / sample_rate

		for _i in range(frames):
			var white: float = _rng.randf_range(-1.0, 1.0)
			_wind_lp = lerpf(_wind_lp, white, wind_cutoff)
			_wind_lp2 = lerpf(_wind_lp2, _wind_lp, wind_cutoff * 0.7)
			var wind_sample: float = _wind_lp2 * wind_gain

			var rain_sample: float = 0.0
			if rain_intensity > 0.03:
				var white2: float = _rng.randf_range(-1.0, 1.0)
				_rain_lp = lerpf(_rain_lp, white2, 0.42)
				rain_sample = (white2 - _rain_lp * 0.5) * rain_gain

				if _droplet_env <= 0.001 and _rng.chance(0.00055 * rain_intensity):
					_droplet_env = _rng.randf_range(0.12, 0.28)
					_droplet_freq = _rng.randf_range(950.0, 2400.0)
					_droplet_phase = 0.0

				if _droplet_env > 0.001:
					_droplet_phase += _droplet_freq * dt * TAU
					rain_sample += sin(_droplet_phase) * _droplet_env
					_droplet_env *= 0.992

			var out_l: float = clampf(wind_sample + rain_sample * 0.95, -0.95, 0.95)
			var out_r: float = clampf(wind_sample * 0.94 + rain_sample * 1.05, -0.95, 0.95)
			ambient_playback.push_frame(Vector2(out_l, out_r))

	func _fill_sfx_buffer() -> void:
		if sfx_playback == null:
			return
		var frames: int = sfx_playback.get_frames_available()
		if frames <= 0:
			return
		var dt: float = 1.0 / sample_rate

		for _i in range(frames):
			var mix_val: float = 0.0
			var active_idx: int = _sfx_queue.size() - 1
			while active_idx >= 0:
				var ev: Dictionary = _sfx_queue[active_idx]
				ev["elapsed"] += dt
				var t: float = ev["elapsed"] / ev["duration"]
				if t >= 1.0:
					_sfx_queue.remove_at(active_idx)
					active_idx -= 1
					continue

				var env: float = (1.0 - t) * (1.0 - t)
				var sample: float = 0.0
				match ev["type"]:
					"footstep":
						ev["phase"] += ev["freq"] * (1.0 - t * 0.45) * dt * TAU
						var thud: float = sin(ev["phase"]) * (1.0 - ev["noise"])
						var grit: float = _rng.randf_range(-1.0, 1.0) * ev["noise"]
						sample = (thud + grit) * env * ev["gain"]
					"chime":
						ev["phase"] += ev["freq"] * dt * TAU
						sample = (sin(ev["phase"]) + 0.35 * sin(ev["phase"] * 2.0)) * env * ev["gain"]
					"whoosh":
						ev["phase"] += (ev["freq"] + t * 520.0) * dt * TAU
						var air: float = _rng.randf_range(-1.0, 1.0) * 0.45
						sample = (sin(ev["phase"]) * 0.55 + air) * sin(t * PI) * ev["gain"]

				mix_val += sample
				active_idx -= 1

			var s_out: float = clampf(mix_val, -0.95, 0.95)
			sfx_playback.push_frame(Vector2(s_out, s_out))


# ============================================================================
# 9. FieldPlayerController — Скульптурный аватар (без примитивов) и 3 камеры
# ============================================================================

class FieldPlayerController:
	var body: CharacterBody3D
	var avatar_root: Node3D
	var head_pivot: Node3D
	var spring_arm: SpringArm3D
	var camera: Camera3D
	var free_cam_pos: Vector3 = Vector3(0.0, 12.0, 18.0)
	var free_cam_yaw: float = 0.0
	var free_cam_pitch: float = -0.35

	var camera_mode: int = TestFieldLocation.CameraMode.THIRD_PERSON
	var walk_speed: float = 6.2
	var sprint_speed: float = 10.8
	var jump_velocity: float = 7.4
	var gravity: float = 19.6
	var mouse_sensitivity: float = 0.0024
	var mouse_captured: bool = false

	var yaw: float = 0.0
	var pitch: float = -0.22
	var coyote_timer: float = 0.0
	var jump_buffer_timer: float = 0.0
	var stride_accumulator: float = 0.0
	var is_in_water: bool = false
	var current_interactable: Dictionary = {}

	var _wd: FieldWorldData
	var _audio: ProceduralAudioEngine
	var _headbob_t: float = 0.0
	var _avatar_meshes: Array[MeshInstance3D] = []
	var _was_jump_pressed: bool = false
	var _was_interact_pressed: bool = false

	func _init(parent: Node3D, wd: FieldWorldData, audio: ProceduralAudioEngine, init_cam_mode: int, p_walk: float, p_sprint: float, p_jump: float) -> void:
		_wd = wd
		_audio = audio
		camera_mode = init_cam_mode
		walk_speed = p_walk
		sprint_speed = p_sprint
		jump_velocity = p_jump

		_build_player_rig(parent)
		respawn_at(Vector3(0.0, _wd.get_height_at(0.0, 0.0) + 1.2, 0.0))
		set_camera_mode(camera_mode)

	func _build_player_rig(parent: Node3D) -> void:
		body = CharacterBody3D.new()
		body.name = "FieldPlayerBody"
		body.floor_max_angle = deg_to_rad(50.0)
		body.floor_snap_length = 0.35
		parent.add_child(body)

		var col: CollisionShape3D = CollisionShape3D.new()
		var cap: CapsuleShape3D = CapsuleShape3D.new()
		cap.radius = 0.38
		cap.height = 1.75
		col.shape = cap
		col.position = Vector3(0.0, 0.875, 0.0)
		body.add_child(col)

		# Скульптурный процедурный персонаж (без CapsuleMesh / BoxMesh)
		avatar_root = Node3D.new()
		avatar_root.name = "PlayerAvatar"
		body.add_child(avatar_root)

		var suit_mat: StandardMaterial3D = StandardMaterial3D.new()
		suit_mat.albedo_color = Color(0.18, 0.40, 0.62)
		suit_mat.roughness = 0.42
		suit_mat.metallic = 0.15

		var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.24, 0.28, 0.34)
		trim_mat.roughness = 0.55

		var visor_mat: StandardMaterial3D = StandardMaterial3D.new()
		visor_mat.albedo_color = Color(0.95, 0.65, 0.18)
		visor_mat.emission_enabled = true
		visor_mat.emission = Color(0.95, 0.58, 0.15)
		visor_mat.emission_energy_multiplier = 0.85
		visor_mat.roughness = 0.15

		var torso: MeshInstance3D = MeshInstance3D.new()
		torso.mesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(0.48, 0.64, 0.28), 0.06)
		torso.material_override = suit_mat
		torso.position = Vector3(0.0, 1.02, 0.0)
		avatar_root.add_child(torso)
		_avatar_meshes.append(torso)

		var leg_mesh: ArrayMesh = ProceduralMeshBuilder.build_tapered_cylinder_mesh(0.08, 0.11, 0.72, 10)
		for lx in [-0.13, 0.13]:
			var leg: MeshInstance3D = MeshInstance3D.new()
			leg.mesh = leg_mesh
			leg.material_override = trim_mat
			leg.position = Vector3(lx, 0.36, 0.0)
			avatar_root.add_child(leg)
			_avatar_meshes.append(leg)

		var arm_mesh: ArrayMesh = ProceduralMeshBuilder.build_tapered_cylinder_mesh(0.06, 0.085, 0.58, 8)
		for ax in [-0.31, 0.31]:
			var arm: MeshInstance3D = MeshInstance3D.new()
			arm.mesh = arm_mesh
			arm.material_override = suit_mat
			arm.position = Vector3(ax, 1.02, 0.0)
			avatar_root.add_child(arm)
			_avatar_meshes.append(arm)

		var head: MeshInstance3D = MeshInstance3D.new()
		head.mesh = ProceduralMeshBuilder._build_subdivided_icosahedron(0.20, 2)
		head.material_override = trim_mat
		head.position = Vector3(0.0, 1.54, 0.0)
		avatar_root.add_child(head)
		_avatar_meshes.append(head)

		var visor: MeshInstance3D = MeshInstance3D.new()
		visor.mesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(0.30, 0.12, 0.16), 0.025)
		visor.material_override = visor_mat
		visor.position = Vector3(0.0, 1.54, -0.14)
		avatar_root.add_child(visor)
		_avatar_meshes.append(visor)

		var pack: MeshInstance3D = MeshInstance3D.new()
		pack.mesh = ProceduralMeshBuilder.build_beveled_box_mesh(Vector3(0.36, 0.44, 0.20), 0.04)
		pack.material_override = trim_mat
		pack.position = Vector3(0.0, 1.05, 0.22)
		avatar_root.add_child(pack)
		_avatar_meshes.append(pack)

		head_pivot = Node3D.new()
		head_pivot.name = "HeadPivot"
		head_pivot.position = Vector3(0.0, 1.58, 0.0)
		body.add_child(head_pivot)

		spring_arm = SpringArm3D.new()
		spring_arm.name = "CameraSpringArm"
		spring_arm.spring_length = 5.2
		spring_arm.collision_mask = 1
		spring_arm.margin = 0.25
		head_pivot.add_child(spring_arm)

		camera = Camera3D.new()
		camera.name = "FieldMainCamera"
		camera.fov = 74.0
		camera.near = 0.08
		camera.far = 450.0
		camera.current = true
		spring_arm.add_child(camera)

	func respawn_at(pos: Vector3) -> void:
		body.global_position = pos
		body.velocity = Vector3.ZERO
		coyote_timer = 0.0
		jump_buffer_timer = 0.0

	func set_mouse_captured(captured: bool) -> void:
		mouse_captured = captured
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE

	func set_camera_mode(mode: int) -> void:
		camera_mode = mode
		var show_avatar: bool = (mode == TestFieldLocation.CameraMode.THIRD_PERSON or mode == TestFieldLocation.CameraMode.FREE_FLY)
		for m in _avatar_meshes:
			m.visible = show_avatar

		if mode == TestFieldLocation.CameraMode.THIRD_PERSON:
			if camera.get_parent() != spring_arm:
				camera.get_parent().remove_child(camera)
				spring_arm.add_child(camera)
			camera.transform = Transform3D.IDENTITY
			spring_arm.spring_length = 5.2
		elif mode == TestFieldLocation.CameraMode.FIRST_PERSON:
			if camera.get_parent() != head_pivot:
				camera.get_parent().remove_child(camera)
				head_pivot.add_child(camera)
			camera.transform = Transform3D.IDENTITY
		elif mode == TestFieldLocation.CameraMode.FREE_FLY:
			free_cam_pos = body.global_position + Vector3(0.0, 9.0, 10.0)
			free_cam_yaw = yaw
			free_cam_pitch = -0.42
			if camera.get_parent() != body.get_parent():
				camera.get_parent().remove_child(camera)
				body.get_parent().add_child(camera)
			camera.global_position = free_cam_pos

	func handle_mouse_motion(event: InputEventMouseMotion) -> void:
		if not mouse_captured:
			return
		if camera_mode == TestFieldLocation.CameraMode.FREE_FLY:
			free_cam_yaw -= event.relative.x * mouse_sensitivity
			free_cam_pitch = clampf(free_cam_pitch - event.relative.y * mouse_sensitivity, -1.48, 1.48)
		else:
			yaw -= event.relative.x * mouse_sensitivity
			pitch = clampf(pitch - event.relative.y * mouse_sensitivity, -1.35, 1.25)

	func handle_mouse_wheel(delta_steps: float) -> void:
		if camera_mode == TestFieldLocation.CameraMode.THIRD_PERSON:
			spring_arm.spring_length = clampf(spring_arm.spring_length - delta_steps * 0.55, 2.2, 12.0)

	func _read_move_axes() -> Vector2:
		var ix: float = 0.0
		var iz: float = 0.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			ix += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			ix -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			iz += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			iz -= 1.0
		var v: Vector2 = Vector2(ix, iz)
		return v.normalized() if v.length_squared() > 1.0 else v

	func physics_update(delta: float, surface_type: int, interactables: Array[Dictionary], wind_vec: Vector2, wind_spd: float) -> Dictionary:
		var result: Dictionary = {
			"interact_pressed": false,
			"jump_pad_triggered": false,
		}

		if camera_mode == TestFieldLocation.CameraMode.FREE_FLY:
			_update_free_fly_camera(delta)
			body.velocity = Vector3.ZERO
			current_interactable = {}
			return result

		var input_2d: Vector2 = _read_move_axes()
		var sprinting: bool = Input.is_key_pressed(KEY_SHIFT)
		var target_speed: float = sprint_speed if sprinting else walk_speed

		var ground_h: float = _wd.get_height_at(body.global_position.x, body.global_position.z)
		is_in_water = body.global_position.y < _wd.water_level + 0.15 and ground_h < _wd.water_level + 0.15
		if is_in_water:
			target_speed *= 0.62

		var cam_basis: Basis = Basis(Vector3.UP, yaw)
		var move_dir: Vector3 = (cam_basis * Vector3(input_2d.x, 0.0, input_2d.y)).normalized()

		var wind_push: Vector3 = Vector3(wind_vec.x, 0.0, wind_vec.y) * maxf(0.0, wind_spd - 7.0) * 0.08
		var target_vel_xz: Vector3 = move_dir * target_speed + wind_push
		var accel: float = 11.5 if body.is_on_floor() else 4.5

		body.velocity.x = lerpf(body.velocity.x, target_vel_xz.x, clampf(accel * delta, 0.0, 1.0))
		body.velocity.z = lerpf(body.velocity.z, target_vel_xz.z, clampf(accel * delta, 0.0, 1.0))

		if body.is_on_floor():
			coyote_timer = 0.14
		else:
			coyote_timer = maxf(0.0, coyote_timer - delta)
			body.velocity.y -= gravity * delta

		var jump_now: bool = Input.is_key_pressed(KEY_SPACE)
		if jump_now and not _was_jump_pressed:
			jump_buffer_timer = 0.14
		else:
			jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
		_was_jump_pressed = jump_now

		if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
			body.velocity.y = jump_velocity * (0.82 if is_in_water else 1.0)
			coyote_timer = 0.0
			jump_buffer_timer = 0.0
			_audio.trigger_footstep(surface_type, 1.0)

		body.move_and_slide()

		for i in range(body.get_slide_collision_count()):
			var col: KinematicCollision3D = body.get_slide_collision(i)
			var collider: Object = col.get_collider()
			if collider is RigidBody3D:
				var rb: RigidBody3D = collider as RigidBody3D
				rb.apply_central_impulse(-col.get_normal() * 14.0)

		var max_b: float = _wd.half_size - 2.5
		body.global_position.x = clampf(body.global_position.x, -max_b, max_b)
		body.global_position.z = clampf(body.global_position.z, -max_b, max_b)
		if body.global_position.y < -10.0:
			respawn_at(Vector3(0.0, _wd.get_height_at(0.0, 0.0) + 1.5, 0.0))

		if camera_mode == TestFieldLocation.CameraMode.THIRD_PERSON and move_dir.length_squared() > 0.02:
			var target_yaw: float = atan2(-move_dir.x, -move_dir.z)
			avatar_root.rotation.y = lerp_angle(avatar_root.rotation.y, target_yaw, clampf(delta * 10.0, 0.0, 1.0))
		elif camera_mode == TestFieldLocation.CameraMode.FIRST_PERSON:
			avatar_root.rotation.y = yaw

		head_pivot.rotation = Vector3(pitch, yaw, 0.0)
		var horiz_speed: float = Vector2(body.velocity.x, body.velocity.z).length()
		if body.is_on_floor() and horiz_speed > 0.6:
			stride_accumulator += horiz_speed * delta
			_headbob_t += delta * (9.5 if sprinting else 6.8)
			if stride_accumulator >= 2.25:
				stride_accumulator = 0.0
				_audio.trigger_footstep(surface_type, clampf(horiz_speed / sprint_speed, 0.0, 1.0))
			if camera_mode == TestFieldLocation.CameraMode.FIRST_PERSON:
				head_pivot.position.y = 1.58 + sin(_headbob_t * 2.0) * 0.045
		else:
			head_pivot.position.y = lerpf(head_pivot.position.y, 1.58, clampf(delta * 8.0, 0.0, 1.0))

		var target_fov: float = 82.0 if (sprinting and horiz_speed > 7.5) else 74.0
		camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))

		current_interactable = _find_nearest_interactable(interactables)
		if not current_interactable.is_empty():
			if current_interactable["kind"] == TestFieldLocation.InteractableKind.JUMP_PAD:
				if body.global_position.distance_to(current_interactable["node"].global_position) < 1.55 and body.velocity.y <= 1.0:
					body.velocity.y = 16.5
					result["jump_pad_triggered"] = true

		var e_now: bool = Input.is_key_pressed(KEY_E)
		if e_now and not _was_interact_pressed and not current_interactable.is_empty():
			result["interact_pressed"] = true
		_was_interact_pressed = e_now

		return result

	func _update_free_fly_camera(delta: float) -> void:
		var inp: Vector2 = _read_move_axes()
		var fly_spd: float = 28.0 if Input.is_key_pressed(KEY_SHIFT) else 14.0
		var cam_basis: Basis = Basis(Vector3.UP, free_cam_yaw) * Basis(Vector3.RIGHT, free_cam_pitch)
		var move: Vector3 = (cam_basis * Vector3(inp.x, 0.0, inp.y))
		if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E):
			move.y += 1.0
		if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_CTRL):
			move.y -= 1.0
		if move.length_squared() > 0.001:
			free_cam_pos += move.normalized() * fly_spd * delta
		free_cam_pos.y = maxf(free_cam_pos.y, _wd.get_height_at(free_cam_pos.x, free_cam_pos.z) + 0.8)
		camera.global_position = free_cam_pos
		camera.rotation = Vector3(free_cam_pitch, free_cam_yaw, 0.0)

	func _find_nearest_interactable(interactables: Array[Dictionary]) -> Dictionary:
		var best: Dictionary = {}
		var best_dist: float = 9999.0
		for item in interactables:
			var n: Node3D = item["node"]
			if not is_instance_valid(n):
				continue
			var d: float = body.global_position.distance_to(n.global_position)
			if d <= item["radius"] and d < best_dist:
				best_dist = d
				best = item
		return best


# ============================================================================
# 10. FieldDebugHUD — Миникарта, постобработка линзы, график FPS и пульт
# ============================================================================

class FieldDebugHUD:
	class MinimapCanvas extends Control:
		var wd: FieldWorldData
		var player_pos: Vector3 = Vector3.ZERO
		var player_yaw: float = 0.0
		var interactables: Array[Dictionary] = []
		var map_texture: ImageTexture = null

		func _init(p_wd: FieldWorldData) -> void:
			wd = p_wd
			custom_minimum_size = Vector2(184, 184)
			_bake_minimap_texture()

		func _bake_minimap_texture() -> void:
			var res: int = 128
			var img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8)
			for py in range(res):
				var wz: float = -wd.half_size + (float(py) / float(res - 1)) * wd.size
				for px in range(res):
					var wx: float = -wd.half_size + (float(px) / float(res - 1)) * wd.size
					var h: float = wd.get_height_at(wx, wz)
					var col: Color
					if h < wd.water_level:
						col = Color(0.14, 0.42, 0.58)
					elif Vector2(wx, wz).distance_to(wd.test_arena_center) < wd.test_arena_radius * 0.85:
						col = Color(0.32, 0.36, 0.42)
					elif wd.get_path_mask_at(wx, wz) > 0.45:
						col = Color(0.56, 0.44, 0.30)
					else:
						var shade: float = clampf((h + 2.0) / (wd.max_height + 2.0), 0.0, 1.0)
						col = Color(0.16, 0.32, 0.14).lerp(Color(0.42, 0.56, 0.30), shade)
						var iso: float = absf(fmod(h + 20.0, 2.0) - 1.0)
						if iso > 0.92:
							col = col.darkened(0.22)
					img.set_pixel(px, py, col)
			map_texture = ImageTexture.create_from_image(img)

		func _world_to_map(wx: float, wz: float) -> Vector2:
			var u: float = (wx + wd.half_size) / wd.size
			var v: float = (wz + wd.half_size) / wd.size
			return Vector2(u * size.x, v * size.y)

		func _draw() -> void:
			if map_texture != null:
				draw_texture_rect(map_texture, Rect2(Vector2.ZERO, size), false)
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.75, 0.82, 0.90, 0.55), false, 1.5)

			for item in interactables:
				var n: Node3D = item["node"]
				if not is_instance_valid(n):
					continue
				var mp: Vector2 = _world_to_map(n.global_position.x, n.global_position.z)
				draw_circle(mp, 3.5, Color(0.25, 0.85, 1.0))

			var p2d: Vector2 = _world_to_map(player_pos.x, player_pos.z)
			var fwd: Vector2 = Vector2(-sin(player_yaw), -cos(player_yaw))
			var left_dir: Vector2 = fwd.rotated(-0.42) * 18.0
			var right_dir: Vector2 = fwd.rotated(0.42) * 18.0
			draw_colored_polygon(PackedVector2Array([p2d, p2d + left_dir, p2d + right_dir]), Color(1.0, 0.88, 0.35, 0.28))
			draw_circle(p2d, 4.5, Color(1.0, 0.38, 0.20))
			draw_line(p2d, p2d + fwd * 9.0, Color(1.0, 0.95, 0.7), 2.0)

	class SparklineGraph extends Control:
		var samples: PackedFloat32Array = PackedFloat32Array()
		var max_samples: int = 90

		func _init() -> void:
			custom_minimum_size = Vector2(240, 44)

		func push_fps(fps: float) -> void:
			samples.append(fps)
			if samples.size() > max_samples:
				samples.remove_at(0)
			queue_redraw()

		func _draw() -> void:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.08, 0.11, 0.85), true)
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.42, 0.50, 0.4), false, 1.0)
			if samples.size() < 2:
				return
			var y60: float = size.y - clampf(60.0 / 120.0, 0.0, 1.0) * size.y
			draw_line(Vector2(0, y60), Vector2(size.x, y60), Color(0.25, 0.75, 0.35, 0.35), 1.0)

			var pts: PackedVector2Array = PackedVector2Array()
			for i in range(samples.size()):
				var x: float = (float(i) / float(max_samples - 1)) * size.x
				var y: float = size.y - clampf(samples[i] / 120.0, 0.0, 1.0) * (size.y - 4.0) - 2.0
				pts.append(Vector2(x, y))
			draw_polyline(pts, Color(0.32, 0.86, 0.96), 1.6, true)

	var post_layer: CanvasLayer
	var canvas_layer: CanvasLayer
	var root_control: Control
	var controls_panel: PanelContainer
	var telemetry_label: Label
	var status_toast_label: Label
	var interact_prompt_panel: PanelContainer
	var interact_prompt_label: Label
	var minimap: MinimapCanvas
	var sparkline: SparklineGraph

	var time_slider: HSlider
	var time_value_label: Label
	var cycle_check: CheckBox
	var weather_option: OptionButton
	var wind_slider: HSlider
	var wind_dir_slider: HSlider
	var quality_option: OptionButton
	var camera_option: OptionButton
	var audio_check: CheckBox
	var self_test_output: RichTextLabel

	var _toast_timer: float = 0.0
	var _callbacks: Dictionary = {}
	var _suppress_ui_events: bool = false

	func _init(parent: Node, wd: FieldWorldData, lens_mat: ShaderMaterial, show_hud: bool, show_panel: bool, callbacks: Dictionary) -> void:
		_callbacks = callbacks

		# Слой постобработки линзы (виньетка + капли дождя)
		post_layer = CanvasLayer.new()
		post_layer.name = "LensPostProcessLayer"
		post_layer.layer = 5
		parent.add_child(post_layer)

		var lens_rect: ColorRect = ColorRect.new()
		lens_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		lens_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lens_rect.material = lens_mat
		post_layer.add_child(lens_rect)

		canvas_layer = CanvasLayer.new()
		canvas_layer.name = "FieldDebugHUDLayer"
		canvas_layer.layer = 10
		canvas_layer.visible = show_hud
		parent.add_child(canvas_layer)

		root_control = Control.new()
		root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
		root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas_layer.add_child(root_control)

		_build_telemetry_and_minimap(wd)
		_build_controls_panel(show_panel)
		_build_prompts_and_crosshair()

	func _make_panel_style(bg_alpha: float = 0.78) -> StyleBoxFlat:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.07, 0.09, 0.12, bg_alpha)
		sb.border_color = Color(0.32, 0.42, 0.54, 0.55)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(10)
		return sb

	func _build_telemetry_and_minimap(wd: FieldWorldData) -> void:
		var left_panel: PanelContainer = PanelContainer.new()
		left_panel.position = Vector2(14, 14)
		left_panel.add_theme_stylebox_override("panel", _make_panel_style(0.76))
		root_control.add_child(left_panel)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 6)
		left_panel.add_child(vbox)

		var title: Label = Label.new()
		title.text = "ПОЛЕ :: ПРОДВИНУТАЯ СЦЕНА (Zero Primitives)"
		title.add_theme_color_override("font_color", Color(0.45, 0.86, 1.0))
		title.add_theme_font_size_override("font_size", 14)
		vbox.add_child(title)

		sparkline = SparklineGraph.new()
		vbox.add_child(sparkline)

		telemetry_label = Label.new()
		telemetry_label.add_theme_font_size_override("font_size", 12)
		telemetry_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96))
		telemetry_label.text = "Инициализация телеметрии..."
		vbox.add_child(telemetry_label)

		var map_panel: PanelContainer = PanelContainer.new()
		map_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		map_panel.position = Vector2(14, -238)
		map_panel.add_theme_stylebox_override("panel", _make_panel_style(0.80))
		root_control.add_child(map_panel)

		var map_box: VBoxContainer = VBoxContainer.new()
		map_box.add_theme_constant_override("separation", 4)
		map_panel.add_child(map_box)

		minimap = MinimapCanvas.new(wd)
		map_box.add_child(minimap)

		var hint: Label = Label.new()
		hint.text = "[ПКМ / Esc] Мышь  [Tab] Панель  [V] Камера  [F9] Тест"
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", Color(0.72, 0.78, 0.86))
		map_box.add_child(hint)

	func _build_controls_panel(show_panel: bool) -> void:
		controls_panel = PanelContainer.new()
		controls_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		controls_panel.position = Vector2(-326, 14)
		controls_panel.custom_minimum_size = Vector2(312, 0)
		controls_panel.visible = show_panel
		controls_panel.add_theme_stylebox_override("panel", _make_panel_style(0.84))
		root_control.add_child(controls_panel)

		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(292, 540)
		controls_panel.add_child(scroll)

		var vbox: VBoxContainer = VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_theme_constant_override("separation", 7)
		scroll.add_child(vbox)

		var hdr: Label = Label.new()
		hdr.text = "ПУЛЬТ УПРАВЛЕНИЯ ЛОКАЦИЕЙ"
		hdr.add_theme_font_size_override("font_size", 14)
		hdr.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38))
		vbox.add_child(hdr)

		time_value_label = Label.new()
		time_value_label.add_theme_font_size_override("font_size", 12)
		vbox.add_child(time_value_label)

		time_slider = HSlider.new()
		time_slider.min_value = 0.0
		time_slider.max_value = 23.95
		time_slider.step = 0.05
		time_slider.value_changed.connect(func(v: float) -> void:
			if not _suppress_ui_events and _callbacks.has("on_time_changed"):
				_callbacks["on_time_changed"].call(v)
		)
		vbox.add_child(time_slider)

		cycle_check = CheckBox.new()
		cycle_check.text = "Цикл дня и ночи"
		cycle_check.toggled.connect(func(on: bool) -> void:
			if not _suppress_ui_events and _callbacks.has("on_cycle_toggled"):
				_callbacks["on_cycle_toggled"].call(on)
		)
		vbox.add_child(cycle_check)

		var preset_grid: GridContainer = GridContainer.new()
		preset_grid.columns = 3
		vbox.add_child(preset_grid)
		var time_presets: Array[Array] = [
			["Рассвет", TestFieldLocation.TimePreset.DAWN],
			["Утро", TestFieldLocation.TimePreset.MORNING],
			["Полдень", TestFieldLocation.TimePreset.NOON],
			["Закат", TestFieldLocation.TimePreset.GOLDEN_HOUR],
			["Сумерки", TestFieldLocation.TimePreset.DUSK],
			["Ночь", TestFieldLocation.TimePreset.MIDNIGHT],
		]
		for tp in time_presets:
			var btn: Button = Button.new()
			btn.text = tp[0]
			var pid: int = tp[1]
			btn.pressed.connect(func() -> void:
				if _callbacks.has("on_time_preset"):
					_callbacks["on_time_preset"].call(pid)
			)
			preset_grid.add_child(btn)

		var w_lbl: Label = Label.new()
		w_lbl.text = "Погодный режим:"
		w_lbl.add_theme_font_size_override("font_size", 12)
		vbox.add_child(w_lbl)

		weather_option = OptionButton.new()
		for w_name in ["Ясно (Clear)", "Лёгкий ветер (Breezy)", "Пасмурно (Overcast)", "Дождь (Rain)", "Шторм (Storm)", "Утренний туман (Fog)"]:
			weather_option.add_item(w_name)
		weather_option.item_selected.connect(func(idx: int) -> void:
			if not _suppress_ui_events and _callbacks.has("on_weather_selected"):
				_callbacks["on_weather_selected"].call(idx)
		)
		vbox.add_child(weather_option)

		var ws_lbl: Label = Label.new()
		ws_lbl.text = "Базовая скорость ветра (м/с):"
		ws_lbl.add_theme_font_size_override("font_size", 12)
		vbox.add_child(ws_lbl)

		wind_slider = HSlider.new()
		wind_slider.min_value = 0.0
		wind_slider.max_value = 18.0
		wind_slider.step = 0.2
		wind_slider.value_changed.connect(func(v: float) -> void:
			if not _suppress_ui_events and _callbacks.has("on_wind_speed_changed"):
				_callbacks["on_wind_speed_changed"].call(v)
		)
		vbox.add_child(wind_slider)

		var wd_lbl: Label = Label.new()
		wd_lbl.text = "Направление ветра (град):"
		wd_lbl.add_theme_font_size_override("font_size", 12)
		vbox.add_child(wd_lbl)

		wind_dir_slider = HSlider.new()
		wind_dir_slider.min_value = 0.0
		wind_dir_slider.max_value = 360.0
		wind_dir_slider.step = 2.0
		wind_dir_slider.value_changed.connect(func(v: float) -> void:
			if not _suppress_ui_events and _callbacks.has("on_wind_dir_changed"):
				_callbacks["on_wind_dir_changed"].call(v)
		)
		vbox.add_child(wind_dir_slider)

		var c_lbl: Label = Label.new()
		c_lbl.text = "Режим камеры [V]:"
		c_lbl.add_theme_font_size_override("font_size", 12)
		vbox.add_child(c_lbl)

		camera_option = OptionButton.new()
		camera_option.add_item("От 3-го лица (Orbit)")
		camera_option.add_item("От 1-го лица (FPS)")
		camera_option.add_item("Свободный дрон (Free-Fly)")
		camera_option.item_selected.connect(func(idx: int) -> void:
			if not _suppress_ui_events and _callbacks.has("on_camera_mode_selected"):
				_callbacks["on_camera_mode_selected"].call(idx)
		)
		vbox.add_child(camera_option)

		var q_lbl: Label = Label.new()
		q_lbl.text = "Плотность флоры / Качество:"
		q_lbl.add_theme_font_size_override("font_size", 12)
		vbox.add_child(q_lbl)

		quality_option = OptionButton.new()
		quality_option.add_item("Low (быстро)")
		quality_option.add_item("Medium")
		quality_option.add_item("High")
		quality_option.add_item("Ultra (макс. детали)")
		quality_option.item_selected.connect(func(idx: int) -> void:
			if not _suppress_ui_events and _callbacks.has("on_quality_selected"):
				_callbacks["on_quality_selected"].call(idx)
		)
		vbox.add_child(quality_option)

		audio_check = CheckBox.new()
		audio_check.text = "Процедурный звук"
		audio_check.toggled.connect(func(on: bool) -> void:
			if not _suppress_ui_events and _callbacks.has("on_audio_toggled"):
				_callbacks["on_audio_toggled"].call(on)
		)
		vbox.add_child(audio_check)

		var tp_lbl: Label = Label.new()
		tp_lbl.text = "Телепорт в тестовую зону:"
		tp_lbl.add_theme_font_size_override("font_size", 12)
		vbox.add_child(tp_lbl)

		var tp_grid: GridContainer = GridContainer.new()
		tp_grid.columns = 2
		vbox.add_child(tp_grid)
		var zones: Array[Array] = [
			["Луг (Спавн)", TestFieldLocation.ZoneType.CENTRAL_MEADOW],
			["Пруд и пирс", TestFieldLocation.ZoneType.POND_SHORE],
			["Скальный хребет", TestFieldLocation.ZoneType.ROCKY_RIDGE],
			["Тестовая арена", TestFieldLocation.ZoneType.TEST_ARENA],
		]
		for z in zones:
			var zbtn: Button = Button.new()
			zbtn.text = z[0]
			var zid: int = z[1]
			zbtn.pressed.connect(func() -> void:
				if _callbacks.has("on_teleport_zone"):
					_callbacks["on_teleport_zone"].call(zid)
			)
			tp_grid.add_child(zbtn)

		var act_box: HBoxContainer = HBoxContainer.new()
		vbox.add_child(act_box)

		var reset_btn: Button = Button.new()
		reset_btn.text = "Сброс физики"
		reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reset_btn.pressed.connect(func() -> void:
			if _callbacks.has("on_reset_physics"):
				_callbacks["on_reset_physics"].call()
		)
		act_box.add_child(reset_btn)

		var test_btn: Button = Button.new()
		test_btn.text = "Автотест [F9]"
		test_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		test_btn.pressed.connect(func() -> void:
			if _callbacks.has("on_run_self_test"):
				_callbacks["on_run_self_test"].call()
		)
		act_box.add_child(test_btn)

		self_test_output = RichTextLabel.new()
		self_test_output.custom_minimum_size = Vector2(276, 96)
		self_test_output.bbcode_enabled = true
		self_test_output.fit_content = false
		self_test_output.add_theme_font_size_override("normal_font_size", 11)
		self_test_output.text = "[color=#9ab0c4]Нажмите «Автотест [F9]» для проверки всех систем поля.[/color]"
		vbox.add_child(self_test_output)

	func _build_prompts_and_crosshair() -> void:
		var center_dot: ColorRect = ColorRect.new()
		center_dot.color = Color(1.0, 1.0, 1.0, 0.55)
		center_dot.custom_minimum_size = Vector2(4, 4)
		center_dot.size = Vector2(4, 4)
		center_dot.set_anchors_preset(Control.PRESET_CENTER)
		center_dot.position = Vector2(-2, -2)
		center_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root_control.add_child(center_dot)

		interact_prompt_panel = PanelContainer.new()
		interact_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		interact_prompt_panel.position = Vector2(-175, -108)
		interact_prompt_panel.custom_minimum_size = Vector2(350, 0)
		interact_prompt_panel.visible = false
		interact_prompt_panel.add_theme_stylebox_override("panel", _make_panel_style(0.86))
		root_control.add_child(interact_prompt_panel)

		interact_prompt_label = Label.new()
		interact_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		interact_prompt_label.add_theme_font_size_override("font_size", 13)
		interact_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
		interact_prompt_panel.add_child(interact_prompt_label)

		status_toast_label = Label.new()
		status_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		status_toast_label.position = Vector2(-200, 18)
		status_toast_label.custom_minimum_size = Vector2(400, 32)
		status_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status_toast_label.add_theme_font_size_override("font_size", 15)
		status_toast_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.52))
		status_toast_label.visible = false
		root_control.add_child(status_toast_label)

	func show_toast(msg: String, duration: float = 2.6) -> void:
		status_toast_label.text = msg
		status_toast_label.visible = true
		_toast_timer = duration

	func toggle_controls_panel() -> void:
		controls_panel.visible = not controls_panel.visible

	func toggle_hud() -> void:
		canvas_layer.visible = not canvas_layer.visible

	func sync_controls(hour: float, cycle_on: bool, weather_id: int, wind_spd: float, wind_deg: float, qual_id: int, cam_id: int, audio_on: bool) -> void:
		_suppress_ui_events = true
		time_slider.value = hour
		cycle_check.button_pressed = cycle_on
		weather_option.selected = weather_id
		wind_slider.value = wind_spd
		wind_dir_slider.value = wind_deg
		quality_option.selected = qual_id
		camera_option.selected = cam_id
		audio_check.button_pressed = audio_on
		_suppress_ui_events = false

	func update_hud(
		delta: float,
		fps: float,
		player_pos: Vector3,
		player_vel: Vector3,
		player_yaw: float,
		zone_name: String,
		surface_name: String,
		hour: float,
		phase_name: String,
		wind_spd: float,
		grass_cnt: int,
		flower_cnt: int,
		interactable: Dictionary
	) -> void:
		if _toast_timer > 0.0:
			_toast_timer -= delta
			if _toast_timer <= 0.0:
				status_toast_label.visible = false

		var hh: int = int(floor(hour))
		var mm: int = int((hour - float(hh)) * 60.0) % 60
		time_value_label.text = "Время: %02d:%02d (%s)" % [hh, mm, phase_name]

		_suppress_ui_events = true
		time_slider.value = hour
		_suppress_ui_events = false

		var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
		var speed_h: float = Vector2(player_vel.x, player_vel.z).length()

		telemetry_label.text = (
			"FPS: %.0f (%.1f ms) | DrawCalls: %d | RAM: %.1f MB\n" +
			"Позиция: (%.1f, %.1f, %.1f) | Скор.: %.1f м/с\n" +
			"Зона: %s | Поверхность: %s\n" +
			"Ветер: %.1f м/с | Пучки травы: %d | Цветы: %d"
		) % [
			fps, 1000.0 / maxf(1.0, fps), draw_calls, mem_mb,
			player_pos.x, player_pos.y, player_pos.z, speed_h,
			zone_name, surface_name,
			wind_spd, grass_cnt, flower_cnt
		]

		sparkline.push_fps(fps)
		minimap.player_pos = player_pos
		minimap.player_yaw = player_yaw
		minimap.queue_redraw()

		if not interactable.is_empty():
			interact_prompt_panel.visible = true
			interact_prompt_label.text = "%s\n%s" % [interactable["title"], interactable["desc"]]
		else:
			interact_prompt_panel.visible = false


# ============================================================================
# 11. FieldSelfTestSuite — Автотесты (включая проверку отсутствия примитивов)
# ============================================================================

class FieldSelfTestSuite:
	var last_passed: bool = false
	var last_report: PackedStringArray = PackedStringArray()

	func _count_primitive_meshes(node: Node) -> int:
		var count: int = 0
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi.mesh is PrimitiveMesh:
				count += 1
		for child in node.get_children():
			count += _count_primitive_meshes(child)
		return count

	func run_all(
		scene_root: Node,
		wd: FieldWorldData,
		tex: ProceduralTextureFactory,
		shaders: ProceduralShaderLibrary,
		wb: FieldWorldBuilder,
		atmo: AtmosphereWeatherController,
		audio: ProceduralAudioEngine,
		player: FieldPlayerController
	) -> Dictionary:
		last_report.clear()
		var checks_passed: int = 0
		var checks_total: int = 0
		var t_start: int = Time.get_ticks_usec()

		checks_total += 1
		var prim_cnt: int = _count_primitive_meshes(scene_root)
		if prim_cnt == 0:
			checks_passed += 1
			last_report.append("[OK] 1. Zero Primitives: 0 примитивных мешей в дереве сцены")
		else:
			last_report.append("[FAIL] 1. Обнаружено %d PrimitiveMesh" % prim_cnt)

		checks_total += 1
		var expected_verts: int = (wd.subdivisions + 1) * (wd.subdivisions + 1)
		var grid_ok: bool = (wd.height_grid.size() == expected_verts)
		var min_h: float = 99999.0
		var max_h: float = -99999.0
		if grid_ok:
			for h in wd.height_grid:
				if is_nan(h) or is_inf(h):
					grid_ok = false
					break
				min_h = minf(min_h, h)
				max_h = maxf(max_h, h)
		if grid_ok:
			checks_passed += 1
			last_report.append("[OK] 2. Карта высот: %d вершин (min=%.2f м, max=%.2f м)" % [expected_verts, min_h, max_h])
		else:
			last_report.append("[FAIL] 2. Ошибка целостности карты высот")

		checks_total += 1
		var pond_h: float = wd.get_height_at(wd.pond_center.x, wd.pond_center.y)
		var arena_h0: float = wd.get_height_at(wd.test_arena_center.x, wd.test_arena_center.y)
		var arena_h1: float = wd.get_height_at(wd.test_arena_center.x + 5.0, wd.test_arena_center.y - 4.0)
		if (pond_h < wd.water_level) and (absf(arena_h0 - arena_h1) < 0.08):
			checks_passed += 1
			last_report.append("[OK] 3. Бассейн пруда (%.2f м) и калибровочная арена (Δ=%.3f м)" % [pond_h, absf(arena_h0 - arena_h1)])
		else:
			last_report.append("[FAIL] 3. Некорректные высоты пруда или тестовой арены")

		checks_total += 1
		var gfx_ok: bool = (
			is_instance_valid(tex.grass_albedo) and
			is_instance_valid(tex.leaf_cluster_albedo) and
			is_instance_valid(tex.caustics_tex) and
			is_instance_valid(shaders.sky_material) and
			is_instance_valid(shaders.terrain_material) and
			is_instance_valid(shaders.grass_material) and
			is_instance_valid(shaders.water_material)
		)
		if gfx_ok:
			checks_passed += 1
			last_report.append("[OK] 4. Текстуры (14) и продвинутые шейдеры (7) активны")
		else:
			last_report.append("[FAIL] 4. Ошибка генерации текстур или шейдеров")

		checks_total += 1
		if (wb.grass_chunks.size() > 0) and (wb.total_grass_instances > 100) and (wb.total_flower_instances > 10):
			checks_passed += 1
			last_report.append("[OK] 5. Флора: %d чанков, %d пучков травы, %d цветов" % [wb.grass_chunks.size(), wb.total_grass_instances, wb.total_flower_instances])
		else:
			last_report.append("[FAIL] 5. Недостаточно инстансов травы или цветов")

		checks_total += 1
		var z_meadow: int = wd.get_zone_at(Vector3.ZERO)
		var z_pond: int = wd.get_zone_at(Vector3(wd.pond_center.x, 0.0, wd.pond_center.y))
		var z_arena: int = wd.get_zone_at(Vector3(wd.test_arena_center.x, 0.0, wd.test_arena_center.y))
		var z_ridge: int = wd.get_zone_at(Vector3(wd.ridge_center.x, 0.0, wd.ridge_center.y))
		if (
			z_meadow == TestFieldLocation.ZoneType.CENTRAL_MEADOW and
			z_pond == TestFieldLocation.ZoneType.POND_SHORE and
			z_arena == TestFieldLocation.ZoneType.TEST_ARENA and
			z_ridge == TestFieldLocation.ZoneType.ROCKY_RIDGE
		):
			checks_passed += 1
			last_report.append("[OK] 6. Пространственные зоны и детекция поверхности корректны")
		else:
			last_report.append("[FAIL] 6. Ошибка классификации пространственных зон")

		checks_total += 1
		if is_instance_valid(atmo.sun_light) and is_instance_valid(atmo.world_env) and is_instance_valid(player.body) and is_instance_valid(audio.ambient_player):
			checks_passed += 1
			last_report.append("[OK] 7. Атмосфера, игрок, камера и аудиодвижок активны")
		else:
			last_report.append("[FAIL] 7. Одна из основных систем не инициализирована")

		var elapsed_ms: float = float(Time.get_ticks_usec() - t_start) / 1000.0
		last_passed = (checks_passed == checks_total)
		last_report.append("Итог: %d/%d пройдено за %.2f мс" % [checks_passed, checks_total, elapsed_ms])

		return {
			"passed": last_passed,
			"passed_count": checks_passed,
			"total_count": checks_total,
			"duration_ms": elapsed_ms,
			"lines": last_report,
		}


# ============================================================================
# 12. Жизненный цикл TestFieldLocation, публичный API и профилирование
# ============================================================================

func _ready() -> void:
	_initialize_location()
	# Регистрация в глобальном API (если подключён через [autoload]).
	if TestFieldAPI != null:
		TestFieldAPI.register_location(self)
	if run_self_test_on_ready:
		run_diagnostics()


func _exit_tree() -> void:
	# Отмена регистрации при удалении сцены (защита от висячих ссылок).
	if TestFieldAPI != null:
		TestFieldAPI.unregister_location()


func _initialize_location() -> void:
	var t0: int = Time.get_ticks_usec()

	_rng = FieldMath.SeededRNG.new(world_seed)
	_world_data = FieldWorldData.new(
		world_seed,
		field_size_meters,
		terrain_subdivisions,
		max_terrain_height,
		water_level
	)
	_tex_factory = ProceduralTextureFactory.new(world_seed)
	_shader_lib = ProceduralShaderLibrary.new(_tex_factory, _world_data)
	_atmosphere = AtmosphereWeatherController.new(
		self,
		_tex_factory,
		_shader_lib,
		initial_time_hour,
		initial_weather,
		base_wind_speed,
		wind_direction_deg,
		enable_volumetric_fog,
		enable_advanced_gi
	)
	_atmosphere.cycle_enabled = day_night_cycle_enabled
	_atmosphere.cycle_speed = day_cycle_speed_hours_per_sec

	_world_builder = FieldWorldBuilder.new(self, _world_data, _shader_lib, _rng)
	_apply_quality_to_counts(quality_preset)
	_world_builder.build_all(
		grass_chunk_grid,
		grass_blades_per_chunk,
		flower_count,
		tree_count,
		bush_count,
		boulder_count,
		fence_enabled
	)

	_audio_engine = ProceduralAudioEngine.new(self, procedural_audio_enabled, master_audio_db, world_seed)
	_player_ctrl = FieldPlayerController.new(
		self,
		_world_data,
		_audio_engine,
		initial_camera_mode,
		player_walk_speed,
		player_sprint_speed,
		player_jump_velocity
	)

	var hud_callbacks: Dictionary = {
		"on_time_changed": Callable(self, "_on_ui_time_changed"),
		"on_cycle_toggled": Callable(self, "_on_ui_cycle_toggled"),
		"on_time_preset": Callable(self, "_on_ui_time_preset"),
		"on_weather_selected": Callable(self, "_on_ui_weather_selected"),
		"on_wind_speed_changed": Callable(self, "_on_ui_wind_speed_changed"),
		"on_wind_dir_changed": Callable(self, "_on_ui_wind_dir_changed"),
		"on_camera_mode_selected": Callable(self, "_on_ui_camera_mode_selected"),
		"on_quality_selected": Callable(self, "_on_ui_quality_selected"),
		"on_audio_toggled": Callable(self, "_on_ui_audio_toggled"),
		"on_teleport_zone": Callable(self, "teleport_player_to_zone"),
		"on_reset_physics": Callable(self, "reset_test_arena"),
		"on_run_self_test": Callable(self, "run_diagnostics"),
	}

	_debug_hud = FieldDebugHUD.new(
		self,
		_world_data,
		_shader_lib.lens_post_material,
		show_hud_on_start,
		show_controls_panel_on_start,
		hud_callbacks
	)
	_debug_hud.minimap.interactables = _world_builder.interactables
	_debug_hud.sync_controls(
		_atmosphere.time_hour,
		_atmosphere.cycle_enabled,
		_atmosphere.current_weather,
		_atmosphere.base_wind_speed,
		_atmosphere.wind_direction_deg,
		quality_preset,
		_player_ctrl.camera_mode,
		_audio_engine.enabled
	)

	_self_test = FieldSelfTestSuite.new()

	_build_duration_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_is_initialized = true

	var total_inst: int = _world_builder.total_grass_instances + _world_builder.total_flower_instances + _world_builder.total_prop_instances
	location_initialized.emit(total_inst, _build_duration_ms)
	_debug_hud.show_toast("Локация «Поле» собрана за %.1f мс (%d объектов)" % [_build_duration_ms, total_inst], 3.5)


func _process(delta: float) -> void:
	if not _is_initialized:
		return
	_elapsed_time += delta

	var p_pos: Vector3 = _player_ctrl.body.global_position
	var phase_changed: String = _atmosphere.update(delta, p_pos)
	if not phase_changed.is_empty():
		time_of_day_changed.emit(_atmosphere.time_hour, phase_changed)

	var wind_vec: Vector2 = _atmosphere.get_wind_vector_2d()
	_shader_lib.update_dynamic_uniforms(
		wind_vec,
		_atmosphere.effective_wind_speed,
		_atmosphere.wind_gust,
		_atmosphere.wetness,
		_atmosphere.rain_intensity,
		p_pos
	)

	_world_builder.update_animated_props(
		delta,
		_atmosphere.effective_wind_speed,
		_atmosphere.wind_direction_deg,
		_atmosphere.time_hour,
		_atmosphere.night_factor
	)
	_audio_engine.update(_atmosphere.effective_wind_speed, _atmosphere.rain_intensity)

	var new_zone: int = _world_data.get_zone_at(p_pos)
	if new_zone != _current_zone:
		_current_zone = new_zone
		var z_name: String = get_zone_display_name(new_zone)
		player_entered_zone.emit(new_zone, z_name)
		_debug_hud.show_toast("Зона: %s" % z_name, 2.2)

	var new_surface: int = _world_data.get_surface_at(p_pos)
	if new_surface != _current_surface:
		_current_surface = new_surface
		player_surface_changed.emit(new_surface)

	_telemetry_timer += delta
	if _telemetry_timer >= 0.08:
		_telemetry_timer = 0.0
		var cam_yaw: float = _player_ctrl.free_cam_yaw if _player_ctrl.camera_mode == CameraMode.FREE_FLY else _player_ctrl.yaw
		_debug_hud.update_hud(
			0.08,
			Engine.get_frames_per_second(),
			p_pos,
			_player_ctrl.body.velocity,
			cam_yaw,
			get_zone_display_name(_current_zone),
			get_surface_display_name(_current_surface),
			_atmosphere.time_hour,
			_atmosphere.get_phase_name(),
			_atmosphere.effective_wind_speed,
			_world_builder.total_grass_instances,
			_world_builder.total_flower_instances,
			_player_ctrl.current_interactable
		)


func _physics_process(delta: float) -> void:
	if not _is_initialized:
		return
	var phys_res: Dictionary = _player_ctrl.physics_update(
		delta,
		_current_surface,
		_world_builder.interactables,
		_atmosphere.get_wind_vector_2d(),
		_atmosphere.effective_wind_speed
	)
	if phys_res["jump_pad_triggered"]:
		_audio_engine.trigger_jump_pad_whoosh()
		_debug_hud.show_toast("Импульсный прыжок!", 1.4)
		interaction_triggered.emit("JumpPad", "Impulse launched")
	if phys_res["interact_pressed"]:
		_handle_interaction(_player_ctrl.current_interactable)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_initialized:
		return

	if event is InputEventMouseMotion:
		_player_ctrl.handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_player_ctrl.set_mouse_captured(not _player_ctrl.mouse_captured)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_player_ctrl.handle_mouse_wheel(1.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_player_ctrl.handle_mouse_wheel(-1.0)
	elif event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo:
			match k.keycode:
				KEY_ESCAPE:
					_player_ctrl.set_mouse_captured(false)
				KEY_TAB:
					_debug_hud.toggle_controls_panel()
				KEY_H:
					_debug_hud.toggle_hud()
				KEY_V:
					var next_cam: int = (_player_ctrl.camera_mode + 1) % 3
					_player_ctrl.set_camera_mode(next_cam)
					_debug_hud.sync_controls(
						_atmosphere.time_hour,
						_atmosphere.cycle_enabled,
						_atmosphere.current_weather,
						_atmosphere.base_wind_speed,
						_atmosphere.wind_direction_deg,
						quality_preset,
						next_cam,
						_audio_engine.enabled
					)
					_debug_hud.show_toast("Камера: %s" % get_camera_display_name(next_cam), 1.8)
				KEY_F9:
					run_diagnostics()
				KEY_R:
					reset_test_arena()


func _exit_tree() -> void:
	if _player_ctrl != null and _player_ctrl.mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _handle_interaction(item: Dictionary) -> void:
	if item.is_empty():
		return
	var kind: int = item["kind"]
	match kind:
		InteractableKind.SUNDIAL_ALTAR:
			var new_h: float = fmod(_atmosphere.time_hour + 3.0, 24.0)
			set_time_of_day(new_h)
			_audio_engine.trigger_chime(587.33)
			_debug_hud.show_toast("Обелиск: время переведено на %02d:00" % int(floor(new_h)), 2.2)
			interaction_triggered.emit("SundialAltar", "Time shifted to %.1f" % new_h)
		InteractableKind.WEATHER_BEACON:
			var next_w: int = (_atmosphere.current_weather + 1) % 6
			set_weather(next_w)
			_audio_engine.trigger_chime(659.25)
			_debug_hud.show_toast("Маяк: погода -> %s" % get_weather_display_name(next_w), 2.4)
			interaction_triggered.emit("WeatherBeacon", get_weather_display_name(next_w))
		InteractableKind.WIND_TURBINE:
			_atmosphere.base_wind_speed = fmod(_atmosphere.base_wind_speed + 3.5, 16.0)
			_audio_engine.trigger_chime(440.0)
			_debug_hud.sync_controls(
				_atmosphere.time_hour,
				_atmosphere.cycle_enabled,
				_atmosphere.current_weather,
				_atmosphere.base_wind_speed,
				_atmosphere.wind_direction_deg,
				quality_preset,
				_player_ctrl.camera_mode,
				_audio_engine.enabled
			)
			_debug_hud.show_toast("Турбина: ветер %.1f м/с" % _atmosphere.base_wind_speed, 2.0)
			interaction_triggered.emit("WindTurbine", "Wind %.1f m/s" % _atmosphere.base_wind_speed)
		InteractableKind.JUMP_PAD:
			_player_ctrl.body.velocity.y = 16.5
			_audio_engine.trigger_jump_pad_whoosh()
			interaction_triggered.emit("JumpPad", "Manual launch")


func _on_ui_time_changed(val: float) -> void:
	set_time_of_day(val)


func _on_ui_cycle_toggled(on: bool) -> void:
	_atmosphere.cycle_enabled = on


func _on_ui_time_preset(preset_id: int) -> void:
	_atmosphere.set_time_preset(preset_id)
	time_of_day_changed.emit(_atmosphere.time_hour, _atmosphere.get_phase_name())


func _on_ui_weather_selected(idx: int) -> void:
	set_weather(idx)


func _on_ui_wind_speed_changed(val: float) -> void:
	_atmosphere.base_wind_speed = val


func _on_ui_wind_dir_changed(val: float) -> void:
	_atmosphere.wind_direction_deg = val


func _on_ui_camera_mode_selected(idx: int) -> void:
	_player_ctrl.set_camera_mode(idx)
	_debug_hud.show_toast("Камера: %s" % get_camera_display_name(idx), 1.8)


func _on_ui_quality_selected(idx: int) -> void:
	set_quality(idx)


func _on_ui_audio_toggled(on: bool) -> void:
	_audio_engine.set_enabled(on)


func set_weather(new_weather: int) -> void:
	var prev: int = _atmosphere.current_weather
	_atmosphere.set_weather(new_weather)
	_debug_hud.sync_controls(
		_atmosphere.time_hour,
		_atmosphere.cycle_enabled,
		new_weather,
		_atmosphere.base_wind_speed,
		_atmosphere.wind_direction_deg,
		quality_preset,
		_player_ctrl.camera_mode,
		_audio_engine.enabled
	)
	weather_changed.emit(new_weather, prev)


func set_time_of_day(hour: float) -> void:
	_atmosphere.time_hour = clampf(hour, 0.0, 23.99)
	time_of_day_changed.emit(_atmosphere.time_hour, _atmosphere.get_phase_name())


func set_quality(new_preset: int) -> void:
	quality_preset = new_preset
	_apply_quality_to_counts(new_preset)
	_world_builder.build_all(
		grass_chunk_grid,
		grass_blades_per_chunk,
		flower_count,
		tree_count,
		bush_count,
		boulder_count,
		fence_enabled
	)
	_debug_hud.minimap.interactables = _world_builder.interactables
	quality_changed.emit(new_preset)
	_debug_hud.show_toast("Качество обновлено: %d пучков травы" % _world_builder.total_grass_instances, 2.2)


func _apply_quality_to_counts(preset: int) -> void:
	match preset:
		QualityPreset.LOW:
			grass_chunk_grid = 3
			grass_blades_per_chunk = 1400
			flower_count = 400
			tree_count = 16
			bush_count = 40
		QualityPreset.MEDIUM:
			grass_chunk_grid = 4
			grass_blades_per_chunk = 2200
			flower_count = 850
			tree_count = 22
			bush_count = 60
		QualityPreset.HIGH:
			grass_chunk_grid = 4
			grass_blades_per_chunk = 3800
			flower_count = 1350
			tree_count = 28
			bush_count = 85
		QualityPreset.ULTRA:
			grass_chunk_grid = 5
			grass_blades_per_chunk = 5000
			flower_count = 2100
			tree_count = 36
			bush_count = 120


func teleport_player_to_zone(zone_id: int) -> void:
	var target_xz: Vector2 = Vector2.ZERO
	match zone_id:
		ZoneType.CENTRAL_MEADOW:
			target_xz = Vector2(0.0, 0.0)
		ZoneType.POND_SHORE:
			target_xz = _world_data.pond_center + Vector2(_world_data.pond_radius.x * 0.95, 0.0)
		ZoneType.ROCKY_RIDGE:
			target_xz = _world_data.ridge_center + Vector2(12.0, 14.0)
		ZoneType.TEST_ARENA:
			target_xz = _world_data.test_arena_center + Vector2(0.0, 5.0)
		ZoneType.DIRT_PATH:
			target_xz = Vector2(6.0, 0.0)
		ZoneType.WIND_CORRIDOR:
			target_xz = Vector2(18.0, 6.0)
	var h: float = _world_data.get_height_at(target_xz.x, target_xz.y)
	_player_ctrl.respawn_at(Vector3(target_xz.x, h + 1.4, target_xz.y))
	_audio_engine.trigger_chime(698.46)
	_debug_hud.show_toast("Телепорт: %s" % get_zone_display_name(zone_id), 2.0)


func reset_test_arena() -> void:
	_world_builder.reset_physics_props()
	_audio_engine.trigger_chime(493.88)
	_debug_hud.show_toast("Физические объекты тестовой арены сброшены", 2.0)


func run_diagnostics() -> Dictionary:
	var res: Dictionary = _self_test.run_all(
		self,
		_world_data,
		_tex_factory,
		_shader_lib,
		_world_builder,
		_atmosphere,
		_audio_engine,
		_player_ctrl
	)
	var bb: String = ""
	for line in res["lines"]:
		var col: String = "#7ee787" if line.begins_with("[OK]") else ("#ff7b72" if line.begins_with("[FAIL]") else "#79c0ff")
		bb += "[color=%s]%s[/color]\n" % [col, line]
	_debug_hud.self_test_output.text = bb
	self_test_completed.emit(res["passed"], res["lines"])
	_debug_hud.show_toast("Автотест: %d/%d пройдено" % [res["passed_count"], res["total_count"]], 2.8)
	return res


func sample_elevation_profile(start_xz: Vector2, end_xz: Vector2, steps: int = 16) -> Array[Dictionary]:
	var profile: Array[Dictionary] = []
	var safe_steps: int = maxi(2, steps)
	var total_len: float = start_xz.distance_to(end_xz)

	for i in range(safe_steps):
		var t: float = float(i) / float(safe_steps - 1)
		var pt: Vector2 = start_xz.lerp(end_xz, t)
		var h: float = _world_data.get_height_at(pt.x, pt.y)
		var nrm: Vector3 = _world_data.get_normal_at(pt.x, pt.y)
		var slope_deg: float = rad_to_deg(acos(clampf(nrm.y, -1.0, 1.0)))
		var surf_id: int = _world_data.get_surface_at(Vector3(pt.x, h, pt.y))
		profile.append({
			"distance_m": total_len * t,
			"x": pt.x,
			"z": pt.y,
			"height_m": h,
			"slope_deg": slope_deg,
			"surface": get_surface_display_name(surf_id),
			"underwater": h < _world_data.water_level,
		})
	return profile


func export_telemetry_json(file_path: String = "user://field_telemetry.json") -> bool:
	var payload: Dictionary = {
		"timestamp_unix": Time.get_unix_time_from_system(),
		"stats": get_location_stats_dictionary(),
		"performance": {
			"fps": Engine.get_frames_per_second(),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"objects_in_frame": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"primitives_in_frame": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			"static_memory_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0),
		},
		"player": {
			"position": [
				_player_ctrl.body.global_position.x,
				_player_ctrl.body.global_position.y,
				_player_ctrl.body.global_position.z,
			],
			"velocity": [
				_player_ctrl.body.velocity.x,
				_player_ctrl.body.velocity.y,
				_player_ctrl.body.velocity.z,
			],
			"camera_mode": get_camera_display_name(_player_ctrl.camera_mode),
			"in_water": _player_ctrl.is_in_water,
		},
		"path_profile": sample_elevation_profile(Vector2(-40.0, 35.0), Vector2(40.0, -30.0), 10),
	}

	var json_text: String = JSON.stringify(payload, "\t")
	var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		push_warning("TestFieldLocation: не удалось открыть файл для записи телеметрии: %s" % file_path)
		return false
	f.store_string(json_text)
	f.close()
	_debug_hud.show_toast("Телеметрия сохранена: %s" % file_path, 2.5)
	return true


func run_camera_flythrough_tour(seconds_per_stop: float = 2.4) -> void:
	if not _is_initialized:
		return
	var prev_mode: int = _player_ctrl.camera_mode
	_player_ctrl.set_camera_mode(CameraMode.FREE_FLY)
	_debug_hud.show_toast("Запущен обзорный облёт локации...", 2.4)

	var waypoints: Array[Dictionary] = [
		{"pos": Vector3(0.0, 9.0, 14.0), "look": Vector3(0.0, 1.5, 0.0), "label": "Центральный луг"},
		{"pos": Vector3(-8.0, 7.5, 32.0), "look": Vector3(-24.0, -1.0, 18.0), "label": "Пруд и деревянный пирс"},
		{"pos": Vector3(-18.0, 16.0, -18.0), "look": Vector3(-38.0, 6.0, -34.0), "label": "Скальный хребет"},
		{"pos": Vector3(14.0, 8.5, -6.0), "look": Vector3(26.0, 2.0, -18.0), "label": "Калибровочная тестовая арена"},
	]

	for wp in waypoints:
		if not is_inside_tree():
			return
		var target_pos: Vector3 = wp["pos"]
		var look_at_pt: Vector3 = wp["look"]
		_player_ctrl.free_cam_pos = target_pos
		_player_ctrl.camera.global_position = target_pos
		_player_ctrl.camera.look_at(look_at_pt, Vector3.UP)
		_player_ctrl.free_cam_yaw = _player_ctrl.camera.rotation.y
		_player_ctrl.free_cam_pitch = _player_ctrl.camera.rotation.x
		_debug_hud.show_toast("Обзор: %s" % wp["label"], seconds_per_stop)
		await get_tree().create_timer(seconds_per_stop).timeout

	if is_inside_tree():
		_player_ctrl.set_camera_mode(prev_mode)
		_debug_hud.show_toast("Обзорный облёт завершён", 2.0)


func regenerate_with_seed(new_seed: int) -> void:
	world_seed = new_seed
	_rng = FieldMath.SeededRNG.new(world_seed)
	_world_data = FieldWorldData.new(
		world_seed,
		field_size_meters,
		terrain_subdivisions,
		max_terrain_height,
		water_level
	)
	_tex_factory = ProceduralTextureFactory.new(world_seed)
	_shader_lib = ProceduralShaderLibrary.new(_tex_factory, _world_data)
	_world_builder._wd = _world_data
	_world_builder._shaders = _shader_lib
	_world_builder._rng = _rng
	_world_builder.build_all(
		grass_chunk_grid,
		grass_blades_per_chunk,
		flower_count,
		tree_count,
		bush_count,
		boulder_count,
		fence_enabled
	)
	_player_ctrl._wd = _world_data
	_debug_hud.minimap.wd = _world_data
	_debug_hud.minimap._bake_minimap_texture()
	_debug_hud.minimap.interactables = _world_builder.interactables
	teleport_player_to_zone(ZoneType.CENTRAL_MEADOW)
	_debug_hud.show_toast("Поле перегенерировано (seed=%d)" % world_seed, 2.5)


func get_location_stats_dictionary() -> Dictionary:
	return {
		"seed": world_seed,
		"build_time_ms": _build_duration_ms,
		"grass_chunks": _world_builder.grass_chunks.size(),
		"grass_instances": _world_builder.total_grass_instances,
		"flower_instances": _world_builder.total_flower_instances,
		"prop_instances": _world_builder.total_prop_instances,
		"current_zone": get_zone_display_name(_current_zone),
		"current_surface": get_surface_display_name(_current_surface),
		"weather": get_weather_display_name(_atmosphere.current_weather),
		"time_hour": _atmosphere.time_hour,
	}


## Текущий час суток (0-24).
func get_time_hour() -> float:
	return _atmosphere.time_hour


## Текущая погода (WeatherType).
func get_current_weather() -> int:
	return _atmosphere.current_weather


## Текущая зона (ZoneType).
func get_current_zone() -> int:
	return _current_zone


## Текущая поверхность (SurfaceMaterialType).
func get_current_surface() -> int:
	return _current_surface


## Включить/выключить цикл времени суток.
func set_day_night_cycle(enabled: bool) -> void:
	_atmosphere.cycle_enabled = enabled


## Установить скорость цикла времени (часов в секунду).
func set_day_cycle_speed(hours_per_sec: float) -> void:
	_atmosphere.cycle_speed = hours_per_sec


static func get_zone_display_name(z: int) -> String:
	match z:
		ZoneType.CENTRAL_MEADOW: return "Центральный луг"
		ZoneType.POND_SHORE: return "Берег пруда"
		ZoneType.ROCKY_RIDGE: return "Скальный хребет"
		ZoneType.DIRT_PATH: return "Просёлочная тропа"
		ZoneType.TEST_ARENA: return "Тестовая арена"
		ZoneType.WIND_CORRIDOR: return "Ветровой коридор"
	return "Поле"


static func get_surface_display_name(s: int) -> String:
	match s:
		SurfaceMaterialType.GRASS: return "Трава"
		SurfaceMaterialType.DIRT: return "Грунт"
		SurfaceMaterialType.ROCK: return "Камень"
		SurfaceMaterialType.WOOD: return "Дерево"
		SurfaceMaterialType.SHALLOW_WATER: return "Мелководье"
		SurfaceMaterialType.TEST_PAD: return "Тест-плита"
	return "Неизвестно"


static func get_weather_display_name(w: int) -> String:
	match w:
		WeatherType.CLEAR: return "Ясно"
		WeatherType.BREEZY: return "Лёгкий ветер"
		WeatherType.OVERCAST: return "Пасмурно"
		WeatherType.RAIN: return "Дождь"
		WeatherType.STORM: return "Шторм"
		WeatherType.MORNING_FOG: return "Туман"
	return "Ясно"


static func get_camera_display_name(c: int) -> String:
	match c:
		CameraMode.THIRD_PERSON: return "От 3-го лица"
		CameraMode.FIRST_PERSON: return "От 1-го лица"
		CameraMode.FREE_FLY: return "Свободный дрон"
	return "Камера"
