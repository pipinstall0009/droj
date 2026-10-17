extends RefCounted
## ============================================================================
## ОКРУЖЕНИЕ ЗИМНЕЙ НОЧИ «Дрожь» — WorldEnvironment + луна + виньетка.
## Все значения — константами в одном месте: так их видно, и так их легко
## вынести в пресеты качества (задел: low/medium/high одним словарём).
## Дальность видимости — ОДИН параметр: он задаёт и плотность тумана, и
## (через стример) дистанции LOD. При просадках FPS режем дальность, а не
## разрешение — картинка остаётся чёткой.
## ============================================================================

## Небо: тёмно-синий зенит, чуть светлее горизонт (зимняя ночь).
const SKY_TOP := Color(0.039, 0.063, 0.133)        # #0A1022
const SKY_HORIZON := Color(0.141, 0.196, 0.31)     # #24324F
## Туман — из гаммы SNOW_SHADOW/STONE, холодный сине-серый.
const FOG_COLOR := Color(0.431, 0.486, 0.58)       # #6E7C94
const MOON_COLOR := Color(0.682, 0.749, 0.91)      # #AEBFE8
const MOON_ENERGY := 0.32
const AMBIENT_ENERGY := 0.45
const EXPOSURE := 1.05
const GLOW_INTENSITY := 0.6
const GLOW_THRESHOLD := 1.0
const GLOW_BLOOM := 0.03
const SSAO_RADIUS := 1.1
const SSAO_INTENSITY := 1.5
const SHADOW_MAX_DISTANCE := 80.0
const MOON_ANGLE := Vector3(-40.0, -30.0, 0.0)

## Плотность тумана из дистанции: на view_distance остаётся ~11% видимости
## (exp(-2.2)), то есть граница подгрузки чанков надёжно спрятана.
const FOG_EXTINCTION := 2.2
const FOG_HEIGHT := 4.0
const FOG_HEIGHT_DENSITY := 0.35
## Туман отключён по решению пользователя (ревью 18.10): мир должен читаться
## насквозь. Важно: за границей плотности тумана теперь видна граница
## подгрузки чанков (112–168 м) — если она начнёт мешать, вернуть true здесь,
## других правок не потребуется.
const FOG_ENABLED := false

## Собирает окружение в parent: WorldEnvironment + луна + виньетка.
## profile — пресет качества (SettingsManager.QUALITY_PRESETS): от него зависят
## плотность тумана, SSAO и дальность теней луны. MSAA/TAA настраивает
## SettingsManager (это свойство корневого вьюпорта, не сцены).
func configure(parent: Node3D, view_distance: float, profile: Dictionary = {}) -> void:
	var env_node := WorldEnvironment.new()
	env_node.name = "WinterEnvironment"
	var env := Environment.new()

	# --- Небо.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = SKY_TOP
	sky_mat.sky_horizon_color = SKY_HORIZON
	sky_mat.sky_curve = 0.15
	sky_mat.sky_energy_multiplier = 0.7
	sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.07)
	sky_mat.ground_horizon_color = SKY_HORIZON
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.1
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.background_sky = sky
	env.background_energy_multiplier = 0.8

	# --- Ambient: небо светит само, тени не проваливаются в чёрное.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = AMBIENT_ENERGY

	# --- Тонмаппинг: ACES, экспозиция без выжигания снега.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = EXPOSURE

	# --- Glow: светятся ТОЛЬКО эмиссивы ярче 1.0 (окна, фонари, угли),
	# подсвеченный снег (0.2–0.4) остаётся матовым.
	env.glow_enabled = true
	env.glow_intensity = GLOW_INTENSITY
	env.glow_strength = 1.0
	env.glow_bloom = GLOW_BLOOM
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = GLOW_THRESHOLD

	# --- Туман: экспоненциальный, с высотной составляющей (низины тонут
	# в дымке), плотность из дальности видимости.
	env.fog_enabled = FOG_ENABLED
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = FOG_COLOR
	env.fog_light_energy = 0.8
	env.fog_density = FOG_EXTINCTION / maxf(view_distance, 1.0)
	env.fog_height = FOG_HEIGHT
	env.fog_height_density = FOG_HEIGHT_DENSITY
	env.fog_sky_affect = 0.0

	# --- SSAO: глубина на стыках low-poly (в low-пресете выключено).
	env.ssao_enabled = bool(profile.get("ssao", true))
	env.ssao_radius = SSAO_RADIUS
	env.ssao_intensity = SSAO_INTENSITY
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.05

	# --- Контраст/насыщенность; зерна плёнки НЕТ (стиль — чистый low-poly).
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06

	# --- Дорогие эффекты выключены осознанно (замерено: 12 FPS на RTX 3070).
	env.sdfgi_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false

	env_node.environment = env
	parent.add_child(env_node)

	# --- Луна: единственный теневой источник (см. пояснение в отчёте).
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = MOON_ANGLE
	moon.light_color = MOON_COLOR
	moon.light_energy = MOON_ENERGY
	moon.shadow_enabled = true
	moon.shadow_blur = 1.0
	moon.directional_shadow_max_distance = float(profile.get("shadow_distance", SHADOW_MAX_DISTANCE))
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	parent.add_child(moon)

	_add_vignette(parent)


## Лёгкая виньетка: радиальный градиент на CanvasLayer. В Environment 4.7
## виньетки нет (проверено пробником API), поэтому это дешёвый TextureRect.
func _add_vignette(parent: Node3D) -> void:
	var layer := CanvasLayer.new()
	layer.name = "VignetteLayer"
	layer.layer = 5
	var tex_rect := TextureRect.new()
	tex_rect.name = "Vignette"
	tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.0))
	gradient.set_color(1, Color(0.01, 0.02, 0.05, 0.4))
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = gradient
	grad_tex.fill = GradientTexture2D.FILL_RADIAL
	grad_tex.fill_from = Vector2(0.5, 0.5)
	grad_tex.fill_to = Vector2(1.0, 0.5)
	grad_tex.width = 512
	grad_tex.height = 512
	tex_rect.texture = grad_tex
	layer.add_child(tex_rect)
	parent.add_child(layer)
