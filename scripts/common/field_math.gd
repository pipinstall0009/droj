extends RefCounted
class_name FieldMath

## ============================================================================
# FieldMath — детерминированная математика для процедурной генерации «Поля»
## ============================================================================
## Извлечено из TestFieldLocation (monolith) и вынесено в отдельный модуль,
## чтобы каждая функция была доступна по отдельности, сохраняя структуру проекта.
## ============================================================================

# --- Вложенный класс: SeededRNG ----------------------------------------------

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


# --- Статические математические функции --------------------------------------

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

	return lerpf(lerpf(lerpf(c000, c100, ux), lerpf(c010, c110, ux), uy),
		lerpf(lerpf(c001, c101, ux), lerpf(c011, c111, ux), uy), uz)


static func fbm_2d(x: float, z: float, seed_val: int, octaves: int = 4) -> float:
	var sum: float = 0.0
	var amp: float = 0.5
	var freq: float = 1.0
	var norm: float = 0.0
	for i in range(octaves):
		sum += amp * (value_noise_2d(x * freq, z * freq, seed_val + i * 137) * 2.0 - 1.0)
		norm += amp
		freq *= 2.03
		amp *= 0.5
	return sum / maxf(0.0001, norm)


static func fbm_3d(p: Vector3, seed_val: int, octaves: int = 4) -> float:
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


static func poisson_disc_sample(bounds_min: Vector2, bounds_max: Vector2, min_dist: float,
		rng: SeededRNG, max_attempts: int = 24) -> Array[Vector2]:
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