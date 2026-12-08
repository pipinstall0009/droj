extends RefCounted
## ============================================================================
## WINTER LIGHT — окружение и луна зимнего мира.
##
## Вынесено из `world_builder.gd`: билдер отвечает за геометрию, а свет живёт
## отдельным модулем. Все числа — из принятой ночной сцены (луна 1.35, ambient
## 0.9, ACES 1.2); менять их только вместе с замером кадра.
## ============================================================================


## Небо, туман, SSAO, Glow и тонмаппинг. Возвращает созданный WorldEnvironment.
static func build_environment(root: Node3D, expensive_gi: bool) -> WorldEnvironment:
	var env_node := WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	root.add_child(env_node)

	var env := Environment.new()

	# Настоящая ночь: ProceduralSky в глубокий индиго / тёмно-фиолетовый, без солнца.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.03, 0.11)
	sky_mat.sky_horizon_color = Color(0.11, 0.045, 0.17)
	sky_mat.sky_curve = 0.09
	sky_mat.sky_energy_multiplier = 0.35
	sky_mat.ground_bottom_color = Color(0.008, 0.012, 0.03)
	sky_mat.ground_horizon_color = Color(0.09, 0.035, 0.14)
	sky_mat.sun_angle_max = 5.0
	sky_mat.sun_curve = 0.05
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.background_sky = sky
	env.background_energy_multiplier = 1.25

	# SDFGI выключен: на инди-железе стоит ~600 МБ VRAM и режет FPS.
	# Вместо него — ACES + Glow + Volumetric Fog дают неоновую ночь без GI-оверхеда.
	# Для мощных ПК можно вернуть: env.sdfgi_enabled = true

	# Луна — единственный источник жёсткого света; тени длинные.
	# Ambient поднят: ночь читается, но силуэты и роботы хорошо различимы.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.29, 0.42)
	env.ambient_light_energy = 0.9

	# --- AAA СВЕТОСИЛА И ТЕНИ (Хирургическая интеграция)
	# SDFGI ОТКЛЮЧЁН (был включён с каскадами 2): на практике даёт катастрофу —
	# FPS 12, Draw Calls 1021, Primitives 652k на RTX 3070 + белые артефакты-
	# «сетки» на экране (известный баг каскадов SDFGI на тёмных ночных сценах).
	# Глубину дают дешёвые SSAO + SSIL; можно вернуть только на очень мощных ПК.
	env.sdfgi_enabled = false
	if expensive_gi:
		# Отскок света от земли и стен изб. min_cell_size и max_distance —
		# именно те два числа, что определяют цену эффекта: сетка вокселей
		# размазывается на всё пространство, поэтому дальность ограничена.
		env.sdfgi_enabled = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.5
		env.sdfgi_max_distance = 120.0
		env.sdfgi_use_occlusion = true
		env.sdfgi_read_sky_light = true
		env.sdfgi_energy = 0.8
		env.sdfgi_bounce_feedback = 0.2
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_detail = 0.5

	# SSIL ОТКЛЮЧЁН: тоже дорогой screen-space ray-marching. SSAO остаётся —
	# он даёт основную глубину на стыках кубов и стоит заметно меньше.
	env.ssil_enabled = false
	env.ssil_radius = 2.5
	env.ssil_intensity = 1.0

	# Базовый экспоненциальный туман (редкий — дальность видимости для боя).
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.014
	env.fog_light_color = Color(0.06, 0.075, 0.13)
	env.fog_sky_affect = 0.0

	# Объёмный туман ОТКЛЮЧЁН: полноэкранный ray-marching стоит ~30-40% FPS
	# (FPS 32 при 1080p на RTX 3070). Оставлен дешёвый экспоненциальный туман,
	# который даёт ту же дымку без ценника по кадрам. God Rays энергия у ламп
	# сохранена на будущее включение на мощном железе.
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.03, 0.04, 0.09)
	env.volumetric_fog_emission = Color(0.006, 0.012, 0.03)
	env.volumetric_fog_length = 48.0
	if expensive_gi:
		# Лучи света от луны и фонарей. Дальность ограничена намеренно: цена
		# эффекта растёт с длиной луча, а на 32 м туман уже перекрыт обычным
		# экспоненциальным и разницы не видно. Тени луны обязательны —
		# без них лучи физически неоткуда взять.
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.03
		env.volumetric_fog_albedo = Color(0.7, 0.75, 0.85)
		env.volumetric_fog_emission = Color(0.05, 0.05, 0.1)
		env.volumetric_fog_length = 32.0
		env.volumetric_fog_detail_spread = 2.0

	# ACES — убирает серую грязь из теней, даёт сочный кинематографичный контраст.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.2

	# Glow: сочный блум вокруг эмиссивных элементов (глаза, фонари, рукоять меча).
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 2.0

	env_node.environment = env
	return env_node


## Луна — единственный источник жёсткого света с длинными тенями.
static func build_lights(root: Node3D) -> DirectionalLight3D:
	var lighting := Node3D.new()
	lighting.name = "Lighting"
	root.add_child(lighting)

	# Жёсткий лунный свет с длинными тенями.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	# Угол ниже прежнего (-52): тени вытягиваются и дают тот самый «длинный
	# вечерний» силуэт. Цвет холоднее — луна не должна быть тёплой, тёплое
	# отдано фонарям и кострам, за счёт этого ночь читается как ночь.
	# Энергия оставлена 1.35: экспозиция (ambient 0.9 + ACES 1.2) уже
	# сбалансирована, понижение здесь просто вернуло бы серые тени обратно.
	moon.rotation_degrees = Vector3(-45, -28, 0)
	moon.light_energy = 1.35
	moon.light_color = Color(0.6, 0.7, 0.95)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	lighting.add_child(moon)
	return moon
