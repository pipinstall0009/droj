extends RefCounted
class_name ProceduralTextureFactory

## ============================================================================
# ProceduralTextureFactory — Процедурные текстуры без внешних ресурсов
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Генерирует траву, грунт, камень,
## каустику воды, сетку арены и материалы частиц полностью в памяти.
## Зависимости: FieldMath.
## ============================================================================

var grass_tex: ImageTexture
var dirt_tex: ImageTexture
var rock_tex: ImageTexture
var grass_nrm: ImageTexture
var dirt_nrm: ImageTexture
var rock_nrm: ImageTexture
var caustic_tex: ImageTexture
var grid_tex: ImageTexture

var particle_rain_material: ParticleProcessMaterial
var particle_pollen_material: ParticleProcessMaterial

var _seed_val: int

func _init(seed: int) -> void:
	_seed_val = seed
	_create_terrain_textures()
	_create_particle_materials()


func _make_flat_tex(w: int, h: int, color: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for _y in range(h):
		for _x in range(w):
			data[idx + 0] = uint8(clampi(int(color.r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(color.g * 255), 0, 255))
			data[idx + 2] = uint8(clampi(int(color.b * 255), 0, 255))
			data[idx + 3] = uint8(clampi(int(color.a * 255), 0, 255))
			idx += 4
	img.set_data(data)
	return img


func _image_to_texture(img: Image) -> ImageTexture:
	var tex := ImageTexture.create_from_image(img, 0)
	return tex


func _create_terrain_textures() -> void:
	grass_tex = _image_to_texture(_make_grass(512, 512))
	dirt_tex = _image_to_texture(_make_dirt(512, 512))
	rock_tex = _image_to_texture(_make_rock(512, 512))
	grass_nrm = _image_to_texture(_make_grass_nrm(512, 512))
	dirt_nrm = _image_to_texture(_make_dirt_nrm(512, 512))
	rock_nrm = _image_to_texture(_make_rock_nrm(512, 512))
	caustic_tex = _image_to_texture(_make_caustic(512, 512))
	grid_tex = _image_to_texture(_make_grid(256, 256))


func _make_grass(w: int, h: int) -> Image:
	var rng: FieldMath.SeededRNG = FieldMath.SeededRNG.new(_seed_val)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var nx: float = float(x) / float(w)
			var ny: float = float(y) / float(h)
			var n: float = FieldMath.value_noise_2d(nx * 6.0, ny * 6.0, _seed_val)
			var base: Color = Color(0.34, 0.52, 0.20).lerp(Color(0.45, 0.62, 0.28), n * 0.35)
			var rnd: float = rng.next_float()
			base.r = clampf(base.r + (rnd - 0.5) * 0.08, 0.0, 1.0)
			base.g = clampf(base.g + (rnd - 0.5) * 0.06, 0.0, 1.0)
			data[idx + 0] = uint8(clampi(int(base.r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(base.g * 255), 0, 255))
			data[idx + 2] = uint8(clampi(int(base.b * 255), 0, 255))
			data[idx + 3] = uint8(clampi(int(rng.chance(0.08) ? 255 : 180), 0, 255))
			idx += 4
	img.set_data(data)
	return img


func _make_dirt(w: int, h: int) -> Image:
	var rng: FieldMath.SeededRNG = FieldMath.SeededRNG.new(_seed_val + 137)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var nx: float = float(x) / float(w)
			var ny: float = float(y) / float(h)
			var n: float = FieldMath.value_noise_2d(nx * 8.0, ny * 8.0, _seed_val + 137)
			var base: Color = Color(0.42, 0.30, 0.20).lerp(Color(0.50, 0.34, 0.22), n * 0.25)
			data[idx + 0] = uint8(clampi(int(base.r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(base.g * 255), 0, 255))
			data[idx + 2] = uint8(clampi(int(base.b * 255), 0, 255))
			data[idx + 3] = uint8(clampi(int(rng.chance(0.05) ? 120 : 255), 0, 255))
			idx += 4
	img.set_data(data)
	return img


func _make_rock(w: int, h: int) -> Image:
	var rng: FieldMath.SeededRNG = FieldMath.SeededRNG.new(_seed_val + 277)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var nx: float = float(x) / float(w)
			var ny: float = float(y) / float(h)
			var n: float = FieldMath.value_noise_2d(nx * 10.0, ny * 10.0, _seed_val + 277)
			var base: Color = Color(0.52, 0.50, 0.48).lerp(Color(0.62, 0.60, 0.58), n * 0.30)
			data[idx + 0] = uint8(clampi(int(base.r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(base.g * 255), 0, 255))
			data[idx + 2] = uint8(clampi(int(base.b * 255), 0, 255))
			data[idx + 3] = uint8(clampi(int(rng.chance(0.03) ? 200 : 255), 0, 255))
			idx += 4
	img.set_data(data)
	return img


func _make_grass_nrm(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var n: float = FieldMath.value_noise_2d(float(x) * 0.03, float(y) * 0.03, _seed_val)
			var nx: float = FieldMath.value_noise_2d(float(x) * 0.05, float(y) * 0.05, _seed_val + 11)
			var ny: float = FieldMath.value_noise_2d(float(x) * 0.07, float(y) * 0.07, _seed_val + 22)
			var r: float = clampf(0.5 + nx * 0.15, 0.0, 1.0)
			var g: float = clampf(0.5 + ny * 0.15, 0.0, 1.0)
			var b: float = 0.95
			data[idx + 0] = uint8(clampi(int(r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(g * 255), 0, 255))
			data[idx + 2] = uint8(clampi(int(b * 255), 0, 255))
			data[idx + 3] = 255
			idx += 4
	img.set_data(data)
	return img


func _make_dirt_nrm(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var r: float = clampf(0.5 + FieldMath.value_noise_2d(float(x) * 0.04, float(y) * 0.04, _seed_val + 33) * 0.12, 0.0, 1.0)
			var g: float = clampf(0.5 + FieldMath.value_noise_2d(float(x) * 0.06, float(y) * 0.06, _seed_val + 44) * 0.12, 0.0, 1.0)
			data[idx + 0] = uint8(clampi(int(r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(g * 255), 0, 255))
			data[idx + 2] = 240
			data[idx + 3] = 255
			idx += 4
	img.set_data(data)
	return img


func _make_rock_nrm(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var r: float = clampf(0.5 + FieldMath.value_noise_2d(float(x) * 0.08, float(y) * 0.08, _seed_val + 55) * 0.22, 0.0, 1.0)
			var g: float = clampf(0.5 + FieldMath.value_noise_2d(float(x) * 0.10, float(y) * 0.10, _seed_val + 66) * 0.22, 0.0, 1.0)
			data[idx + 0] = uint8(clampi(int(r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(g * 255), 0, 255))
			data[idx + 2] = 230
			data[idx + 3] = 255
			idx += 4
	img.set_data(data)
	return img


func _make_caustic(w: int, h: int) -> Image:
	var rng: FieldMath.SeededRNG = FieldMath.SeededRNG.new(_seed_val + 707)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var nx: float = float(x) / float(w)
			var ny: float = float(y) / float(h)
			var n: float = FieldMath.value_noise_2d(nx * 4.0, ny * 4.0, _seed_val + 707)
			var n2: float = FieldMath.value_noise_2d(nx * 12.0, ny * 12.0, _seed_val + 717)
			var val: float = clampf((n * 0.6 + n2 * 0.4) * 1.8, 0.0, 1.0)
			var c: Color = Color(val, val * 0.85, val * 0.70, 1.0)
			data[idx + 0] = uint8(clampi(int(c.r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(c.g * 255), 0, 255))
			data[idx + 2] = uint8(clampi(int(c.b * 255), 0, 255))
			data[idx + 3] = uint8(clampi(int(c.a * 255), 0, 255))
			idx += 4
	img.set_data(data)
	return img


func _make_grid(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		for x in range(w):
			var cx: bool = float(x % 32) < 2.0
			var cy: bool = float(y % 32) < 2.0
			var col: Color = Color.BLACK if (cx or cy) else Color(0.18, 0.22, 0.20)
			data[idx + 0] = uint8(clampi(int(col.r * 255), 0, 255))
			data[idx + 1] = uint8(clampi(int(col.g * 255), 0, 255))
			data[idx + 2] = uint8(clampi(int(col.b * 255), 0, 255))
			data[idx + 3] = 255
			idx += 4
	img.set_data(data)
	return img


func _create_particle_materials() -> void:
	particle_rain_material = ParticleProcessMaterial.new()
	particle_rain_material.lifetime = 0.45
	particle_rain_material.one_shot = false
	particle_rain_material.explosiveness = 0.0
	particle_rain_material.speed_scale = 1.0
	particle_rain_material.process_material = null

	particle_pollen_material = ParticleProcessMaterial.new()
	particle_pollen_material.lifetime = 4.0
	particle_pollen_material.one_shot = false
	particle_pollen_material.explosiveness = 0.0
	particle_pollen_material.speed_scale = 0.4