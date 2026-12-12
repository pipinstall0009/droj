extends Node
class_name AtmosphereWeatherController

## ============================================================================
# AtmosphereWeatherController — Погода, время суток, ветер, освещение, частицы
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Управляет небом, солнцем, луной,
## дождём, пыльцой, туманом и циклом времени суток.
## Зависимости: FieldEnums, ProceduralTextureFactory, ProceduralShaderLibrary.
## ============================================================================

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

var current_weather: int = FieldEnums.WeatherType.BREEZY
var target_weather: int = FieldEnums.WeatherType.BREEZY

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
	moon_light.shadow_enabled = false
	root_node.add_child(moon_light)


func _setup_particles(tex: ProceduralTextureFactory) -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "RainParticles"
	rain_particles.process_material = tex.particle_rain_material
	rain_particles.amount_ratio = 0.0
	rain_particles.emitting = false
	root_node.add_child(rain_particles)

	pollen_particles = GPUParticles3D.new()
	pollen_particles.name = "PollenParticles"
	pollen_particles.process_material = tex.particle_pollen_material
	pollen_particles.amount_ratio = 0.5
	pollen_particles.emitting = true
	root_node.add_child(pollen_particles)


func apply_weather_immediately(weather: int) -> void:
	current_weather = weather
	target_weather = weather

	match weather:
		FieldEnums.WeatherType.CLEAR:
			base_wind_speed = 3.0
			rain_intensity = 0.0
			fog_density = 0.002
			cloud_cover = 0.15
			cloud_darkness = 0.0
		FieldEnums.WeatherType.BREEZY:
			base_wind_speed = 4.2
			rain_intensity = 0.0
			fog_density = 0.003
			cloud_cover = 0.25
			cloud_darkness = 0.05
		FieldEnums.WeatherType.OVERCAST:
			base_wind_speed = 5.0
			rain_intensity = 0.05
			fog_density = 0.005
			cloud_cover = 0.75
			cloud_darkness = 0.25
		FieldEnums.WeatherType.RAIN:
			base_wind_speed = 6.0
			rain_intensity = 0.55
			fog_density = 0.008
			cloud_cover = 0.9
			cloud_darkness = 0.5
		FieldEnums.WeatherType.STORM:
			base_wind_speed = 10.0
			rain_intensity = 0.9
			fog_density = 0.012
			cloud_cover = 1.0
			cloud_darkness = 0.75
		FieldEnums.WeatherType.MORNING_FOG:
			base_wind_speed = 2.0
			rain_intensity = 0.0
			fog_density = 0.02
			cloud_cover = 0.95
			cloud_darkness = 0.3


func set_weather(new_weather: int) -> void:
	var prev: int = current_weather
	current_weather = new_weather
	target_weather = new_weather
	apply_weather_immediately(new_weather)


func get_wind_vector_2d() -> Vector2:
	var rad: float = deg_to_rad(wind_direction_deg)
	return Vector2(cos(rad), sin(rad))


func set_time_preset(preset_id: int) -> void:
	match preset_id:
		FieldEnums.TimePreset.DAWN: time_hour = 5.5
		FieldEnums.TimePreset.MORNING: time_hour = 10.0
		FieldEnums.TimePreset.NOON: time_hour = 13.5
		FieldEnums.TimePreset.GOLDEN_HOUR: time_hour = 17.5
		FieldEnums.TimePreset.DUSK: time_hour = 20.0
		FieldEnums.TimePreset.MIDNIGHT: time_hour = 1.0


func get_phase_name() -> String:
	var h: float = time_hour
	if h >= 4.5 and h < 7.0:
		return "raссвет"
	elif h >= 7.0 and h < 11.5:
		return "утро"
	elif h >= 11.5 and h < 15.5:
		return "полдень"
	elif h >= 15.5 and h < 19.5:
		return "вечер"
	elif h >= 19.5 and h < 22.0:
		return "сумерки"
	else:
		return "ночь"


func update(delta: float, player_pos: Vector3) -> String:
	if cycle_enabled:
		time_hour += delta * cycle_speed
		time_hour = fmod(time_hour + 24.0, 24.0)

	# Плавный переход погоды
	if current_weather != target_weather:
		var step: float = delta * 0.5
		current_weather = lerpf(current_weather, target_weather, step)
		if abs(current_weather - target_weather) < 0.01:
			current_weather = target_weather

	effective_wind_speed = base_wind_speed + wind_gust * sin(Time.get_ticks_msec() * 0.007)
	rain_intensity = clampf(rain_intensity, 0.0, 1.0)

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