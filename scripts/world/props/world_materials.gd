extends RefCounted
## ============================================================================
## WORLD MATERIALS — кэш материалов мира (albedo / roughness / metallic / emission).
##
## Вынесено из `world_builder.gd`: билдер отвечает за раскладку деревни, а не за
## жизненный цикл ресурсов. Ключ кэша — смысловое имя (`house_wall`, `lamp_glow`),
## одинаковый материал живёт одним Resource на все меши.
##
## ShaderMaterial (трава, кроны) сюда не попадает — у них свои параметры.
## ============================================================================

## Микрорельеф шероховатости: одна текстура на весь мир, создаётся лениво.
var enable_detail: bool = true

var _cache: Dictionary = {}
var _detail_noise: NoiseTexture2D


## Материал по ключу. Повторный вызов с тем же ключом возвращает первый вариант;
## если альбедо разошлось — предупреждение (ключ переиспользован по ошибке).
func get_or_create(key: StringName, albedo: Color, roughness: float = 1.0,
		metallic: float = 0.0, emission: Color = Color.BLACK,
		emission_energy: float = 0.0) -> StandardMaterial3D:
	if _cache.has(key):
		var cached := _cache[key] as StandardMaterial3D
		if not cached.albedo_color.is_equal_approx(albedo):
			push_warning("Material cache: key '%s' reused with different albedo — keeping first version." % key)
		return cached
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if enable_detail:
		# Шероховатость перестаёт быть константой и «играет» по поверхности.
		# Трипланар в мировых координатах обязателен: иначе одна и та же текстура
		# растянется на 90-метровом полу и сожмётся в неразличимое пятно на бочке.
		# Он же снимает зависимость от UV, которых у примитивов нет вовсе.
		mat.roughness_texture = _detail_texture()
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_cache[key] = mat
	return mat


## Карта микрорельефа, одна на весь мир. Градиент поджат в верхнюю часть
## диапазона: шум должен разнообразить шероховатость, а не превратить все
## поверхности в глянец (белый = 1.0 = исходная шероховатость без изменений).
func _detail_texture() -> NoiseTexture2D:
	if _detail_noise != null:
		return _detail_noise
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.72, 0.72))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	_detail_noise = tex
	return tex


## Сколько материалов реально создано (для тестов и отчётов).
func size() -> int:
	return _cache.size()
