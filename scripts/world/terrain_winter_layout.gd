extends Node3D

## ============================================================================
## WINTER TERRAIN — рельеф зимней локации 500×500 м.
## Идея из «senior blueprint» (heightmap + slope-снег), но на реальном API:
##   • FastNoiseLite → PackedFloat32Array высот (никаких FastNoise2/Image-хаков);
##   • один ArrayMesh из PackedArray (≈1 draw call), нормали — аналитически;
##   • коллизия — trimesh из этого же меша (точное совпадение с визуалом,
##     никаких HeightMapShape3D с масштабированием и зеркалированием);
##   • материал — spatial-шейдер: снег на пологих участках, камень на склонах.
## Центр карты (поляна спавна) принудительно выровнен в 0, чтобы игрок и
## первые объекты не оказывались на случайной крутизне.
## ============================================================================

const WORLD_SIZE: float = 500.0
const RESOLUTION: int = 128            # 128×128 вершин (~4 м сетка)
const HEIGHT_SCALE: float = 9.0        # амплитуда рельефа, ±м
const NOISE_FREQ: float = 0.006        # длина волны ~166 м
const FLAT_INNER: float = 26.0         # радиус ровной площадки: деревня S0 (±30)
const FLAT_OUTER: float = 45.0         # с этого радиуса рельеф полный

const SNOW_SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 1.0);
uniform vec3 rock_color : source_color = vec3(0.38, 0.41, 0.46);
uniform float slope_start = 0.12;
uniform float slope_end = 0.38;
uniform float noise_scale = 34.0;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// 0 — плоское плато, 1 — вертикальная стена.
	float steep = 1.0 - clamp(dot(normalize(world_normal), vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
	float snow_mask = 1.0 - smoothstep(slope_start, slope_end, steep);
	float n = value_noise(world_pos.xz / noise_scale);
	snow_mask *= 0.86 + 0.14 * n;
	ALBEDO = mix(rock_color, snow_color, snow_mask);
	ROUGHNESS = mix(0.95, 0.72, snow_mask);
	SPECULAR = 0.3;
}
"""

var _height_data: PackedFloat32Array = PackedFloat32Array()
var _mesh_instance: MeshInstance3D = null


## Сгенерировать рельеф: высоты → меш → коллизия. Синхронно за ~десятки мс.
## height_modifier — необязательная чистая функция (x, z) → Δвысоты (ущелье S5):
## запекается в heightfield, поэтому height_at остаётся единственным
## источником правды и для спавна пропов, и для коллизии.
func generate(seed_value: int, height_modifier: Callable = Callable()) -> void:
	var start := Time.get_ticks_msec()
	_build_heights(seed_value, height_modifier)
	_build_mesh()
	_build_collision()
	print("[WinterTerrain] %d×%d, %.0f м — собрано за %d мс" % [
		RESOLUTION, RESOLUTION, WORLD_SIZE, Time.get_ticks_msec() - start,
	])


## Высота рельефа в мировых координатах (билинейно по сетке высот).
func height_at(wx: float, wz: float) -> float:
	var cell: float = WORLD_SIZE / float(RESOLUTION - 1)
	var fx: float = clampf((wx + WORLD_SIZE * 0.5) / cell, 0.0, float(RESOLUTION - 1))
	var fz: float = clampf((wz + WORLD_SIZE * 0.5) / cell, 0.0, float(RESOLUTION - 1))
	var xi: int = mini(int(fx), RESOLUTION - 2)
	var zi: int = mini(int(fz), RESOLUTION - 2)
	var tx: float = fx - float(xi)
	var tz: float = fz - float(zi)
	var h00 := _height_data[zi * RESOLUTION + xi]
	var h10 := _height_data[zi * RESOLUTION + xi + 1]
	var h01 := _height_data[(zi + 1) * RESOLUTION + xi]
	var h11 := _height_data[(zi + 1) * RESOLUTION + xi + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func get_mesh_instance() -> MeshInstance3D:
	return _mesh_instance


# ------------------------------------------------------------------ высоты

func _build_heights(seed_value: int, height_modifier: Callable = Callable()) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = NOISE_FREQ
	noise.fractal_octaves = 4
	noise.fractal_lacunarity = 2.1
	noise.fractal_gain = 0.45

	var cell: float = WORLD_SIZE / float(RESOLUTION - 1)
	var half: float = WORLD_SIZE * 0.5
	_height_data.resize(RESOLUTION * RESOLUTION)
	for zi in RESOLUTION:
		for xi in RESOLUTION:
			var wx: float = xi * cell - half
			var wz: float = zi * cell - half
			var h: float = noise.get_noise_2d(wx, wz) * HEIGHT_SCALE
			# Поляна спавна — плоская; рельеф набирает силу к периферии.
			h *= smoothstep(FLAT_INNER, FLAT_OUTER, Vector2(wx, wz).length())
			if height_modifier.is_valid():
				h += float(height_modifier.call(wx, wz))
			_height_data[zi * RESOLUTION + xi] = h


## Нормаль вершины через центральные разности (аналитически, без MeshDataTool).
func _normal_at(xi: int, zi: int, cell: float) -> Vector3:
	var x0: int = maxi(xi - 1, 0)
	var x1: int = mini(xi + 1, RESOLUTION - 1)
	var z0: int = maxi(zi - 1, 0)
	var z1: int = mini(zi + 1, RESOLUTION - 1)
	var dhdx: float = (_height_data[zi * RESOLUTION + x1] - _height_data[zi * RESOLUTION + x0]) \
		/ (float(x1 - x0) * cell)
	var dhdz: float = (_height_data[z1 * RESOLUTION + xi] - _height_data[z0 * RESOLUTION + xi]) \
		/ (float(z1 - z0) * cell)
	return Vector3(-dhdx, 1.0, -dhdz).normalized()


# ------------------------------------------------------------------ меш и коллизия

func _build_mesh() -> void:
	var cell: float = WORLD_SIZE / float(RESOLUTION - 1)
	var half: float = WORLD_SIZE * 0.5
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(RESOLUTION * RESOLUTION)
	normals.resize(RESOLUTION * RESOLUTION)
	for zi in RESOLUTION:
		for xi in RESOLUTION:
			var idx: int = zi * RESOLUTION + xi
			verts[idx] = Vector3(xi * cell - half, _height_data[idx], zi * cell - half)
			normals[idx] = _normal_at(xi, zi, cell)

	var indices := PackedInt32Array()
	indices.resize((RESOLUTION - 1) * (RESOLUTION - 1) * 6)
	var k: int = 0
	for zi in RESOLUTION - 1:
		for xi in RESOLUTION - 1:
			var a: int = zi * RESOLUTION + xi
			var b: int = a + 1
			var c: int = a + RESOLUTION
			var d: int = c + 1
			# Винтинг — по часовой стрелке для взгляда СВЕРХУ: иначе Godot считает
			# треугольники вывернутыми, шейдинг идёт по перевёрнутой нормали и
			# рельеф чёрный (видно было только с выключенным туманом).
			indices[k] = a
			indices[k + 1] = b
			indices[k + 2] = c
			indices[k + 3] = b
			indices[k + 4] = d
			indices[k + 5] = c
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "SnowTerrain"
	_mesh_instance.mesh = mesh
	_mesh_instance.material_override = _make_snow_material()
	add_child(_mesh_instance)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var col := CollisionShape3D.new()
	var shape: ConcavePolygonShape3D = (_mesh_instance.mesh as ArrayMesh).create_trimesh_shape()
	# Грань меша видна с любой стороны (cull_disabled в шейдере), а физика
	# по умолчанию односторонняя — без этого игрок проваливается под рельеф.
	shape.backface_collision = true
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _make_snow_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = SNOW_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat
