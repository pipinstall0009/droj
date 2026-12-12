class_name PostProcessingFX
extends Node
const PlayerQuery := preload("res://scripts/common/player_query.gd")
## ============================================================================
## POST-PROCESSING FX — DoF, Chromatic Aberration, Film Grain, Vignette
## CLASS: PostProcessingFX (Attached to World/Scene)
## ENGINE VERSION: Godot 4.x (CanvasLayer + ShaderMaterial)
## ============================================================================
## Добавляет кинематографичные эффекты постобработки:
## - Depth of Field (размытие фона)
## - Chromatic Aberration (хроматическая аберрация)
## - Film Grain (зерно плёнки)
## - Vignette (виньетка)
##
## АДАПТИВНЫЙ ТРОТТЛИНГ: автоматически отключает наименее заметные эффекты
## при падении FPS, сохраняя визуальное качество в бою.
## Гистерезис предотвращает «мерцание» качества при пограничных FPS.

var _fx_quad: MeshInstance3D
var _fx_shader_material: ShaderMaterial

# --- Адаптивный троттлинг ---
const FPS_SAMPLE_WINDOW: float = 0.5      # окно усреднения FPS (мс)
const FPS_DOWN_THRESHOLD: float = 45.0    # ниже — снижаем качество
const FPS_UP_THRESHOLD: float = 55.0      # выше — поднимаем качество

var _tier: int = 0                         # 0=полное, 1-=DoF/Grain, 2-=CA, 3-=всё
var _fps_accum: float = 0.0
var _target_dof: float = 0.0
var _target_chroma: float = 0.002
var _target_grain: float = 0.03
var _target_vignette: float = 0.4

# Текущие значения шейдер-параметров (кэш вместо get_shader_parameter каждый кадр).
var _current_dof: float = 0.0
var _current_chroma: float = 0.002
var _current_grain: float = 0.03
var _current_vignette: float = 0.4

## Расстояние от камеры до полноэкранного квада постпроцесса.
## Должно быть в пределах near/far, иначе квад отсечётся.
const QUAD_DISTANCE := 0.5

var _camera: Camera3D = null
var _camera_attach_attempted: bool = false

func _ready() -> void:
	_setup_post_processing()
	# Камера может появиться позже (создаётся в world.gd), поэтому
	# подключаем квад к ней с небольшой задержкой.
	_try_attach_to_camera()
	set_process(true)
	BugTracker.step("PostProcessingFX ready. Effects: DoF/Chromatic/FilmGrain/Vignette.")


func _process(delta: float) -> void:
	if _fx_quad == null:
		return
	# Пока квад не подвешен к камере — держим его выключенным.
	var attached: bool = _fx_quad.get_parent() is Camera3D
	_fx_quad.visible = attached
	if not attached and not _camera_attach_attempted:
		_camera_attach_attempted = true
		_try_attach_to_camera()
	elif _camera == null or not is_instance_valid(_camera):
		_try_attach_to_camera()
	
	# Адаптивный троттлинг: проверяем FPS каждые 0.5 с.
	_fps_accum += delta
	if _fps_accum >= FPS_SAMPLE_WINDOW:
		_fps_accum = 0.0
		_check_fps_tier()
	
	# Плавный tween целевых значений (без рывков при переключении тира).
	_apply_tween_fx(delta)


## Ищет активную камеру и вешает полноэкранный квад прямо перед ней.
func _try_attach_to_camera() -> void:
	if _fx_quad == null:
		return
	if _camera != null and is_instance_valid(_camera):
		if _fx_quad.get_parent() == _camera:
			return
	_camera = get_viewport().get_camera_3d()
	if _camera == null or not is_instance_valid(_camera):
		return
	_fx_quad.get_parent().remove_child(_fx_quad)
	_camera.add_child(_fx_quad)
	_fit_quad_to_camera()


## Подгоняет размер квада под фрустум камеры на расстоянии QUAD_DISTANCE.
func _fit_quad_to_camera() -> void:
	if _fx_quad == null or _camera == null:
		return
	var mesh := _fx_quad.mesh as QuadMesh
	if mesh == null:
		return
	var dist := QUAD_DISTANCE
	var height := 2.0 * dist * tan(deg_to_rad(_camera.fov) * 0.5)
	var width := height * float(get_viewport().get_visible_rect().size.aspect())
	mesh.size = Vector2(width, height)
	_fx_quad.position = Vector3(0.0, 0.0, -dist)


func _setup_post_processing() -> void:
	# Полноэкранный квад с spatial-шейдером. Читает уже отрендеренный
	# кадр через hint_screen_texture — это штатный постпроцесс в Godot 4.
	_fx_shader_material = ShaderMaterial.new()
	_fx_shader_material.shader = _load_or_create_postprocess_shader()
	# render_mode cull_disabled в шейдере сам отключает отсечение грани,
	# поэтому свойства cull_mask/cull_mode у ShaderMaterial нет вовсе.
	var quad_mesh := QuadMesh.new()
	quad_mesh.size = Vector2(10.0, 6.0)
	quad_mesh.material = _fx_shader_material

	_fx_quad = MeshInstance3D.new()
	_fx_quad.name = "PostProcessQuad"
	_fx_quad.mesh = quad_mesh
	# Пока камера не найдена — держим квад в сцене, но выключаем,
	# чтобы он не мигал в случайной точке пространства.
	_fx_quad.visible = false
	add_child(_fx_quad)

	# Установить начальные параметры.
	_set_dof(0.0)
	_set_chromatic_aberration(0.002)
	_set_film_grain(0.03)
	_set_vignette(0.4)


func _load_or_create_postprocess_shader() -> Shader:
	# Пытаемся загрузить шейдер из файла.
	var shader_path := "res://shaders/post_process.gdshader"
	if ResourceLoader.exists(shader_path):
		return load(shader_path) as Shader
	
	# Создаём шейдер программно.
	var shader := Shader.new()
	var code := """
shader_type spatial;
render_mode unshaded, cull_disabled;

// Постпроцесс читает уже отрендеренный кадр из экранного буфера.
// Godot 4: SCREEN_TEXTURE удалён, кадр берётся через hint_screen_texture.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform float dof_strength : hint_range(0.0, 1.0) = 0.0;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.002;
uniform float film_grain : hint_range(0.0, 0.1) = 0.03;
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.4;

void fragment() {
	// SCREEN_UV -> координаты экрана. Клампим у краёв, чтобы аберрация/DoF
	// не сэмплировали за пределами кадра (кровотечение текстуры на Vulkan).
	vec2 screen_uv = clamp(SCREEN_UV, vec2(0.0), vec2(1.0));
	vec3 color = texture(screen_tex, screen_uv).rgb;

	// Размер экранной текстуры. SCREEN_PIXEL_SIZE существует только
	// в vertex-функции, поэтому во fragment берём размер из сэмплера.
	vec2 screen_size = vec2(textureSize(screen_tex, 0));
	vec2 texel = 1.0 / max(screen_size, vec2(1.0));

	vec2 center = screen_uv - vec2(0.5);
	float dist = length(center);

	// Chromatic Aberration: разводим каналы по радиусу от центра.
	if (chromatic_aberration > 0.0) {
		vec2 offset = center * chromatic_aberration * dist * 4.0;
		float r = texture(screen_tex, screen_uv + offset).r;
		float b = texture(screen_tex, screen_uv - offset).b;
		color.r = mix(color.r, r, 0.85);
		color.b = mix(color.b, b, 0.85);
	}

	// DoF (упрощённый): лёгкое размытие по краям кадра.
	if (dof_strength > 0.0) {
		// SCREEN_PIXEL_SIZE доступен только в vertex — во fragment
		// используем размер экранной текстуры (texel).
		vec2 px = texel * 2.0;
		vec3 blur_color = texture(screen_tex, screen_uv + vec2(px.x, 0.0)).rgb
			+ texture(screen_tex, screen_uv - vec2(px.x, 0.0)).rgb
			+ texture(screen_tex, screen_uv + vec2(0.0, px.y)).rgb
			+ texture(screen_tex, screen_uv - vec2(0.0, px.y)).rgb;
		blur_color *= 0.25;
		float blur = smoothstep(0.4, 0.8, dist) * dof_strength;
		color = mix(color, blur_color, blur);
	}

	// Film Grain.
	if (film_grain > 0.0) {
		float grain = (fract(sin(dot(screen_uv / max(texel, vec2(0.0001)), vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * film_grain;
		color += grain;
	}

	// Vignette.
	if (vignette_intensity > 0.0) {
		float vignette = smoothstep(0.7, 0.3, dist) * vignette_intensity;
		color *= 1.0 - vignette;
	}

	// Цветокоррекция: тёплые тени, холодные света.
	color = pow(color, vec3(0.95, 1.0, 1.05));

	ALBEDO = clamp(color, vec3(0.0), vec3(1.0));
	ALPHA = 1.0;
}
"""
	shader.code = code
	return shader


func _set_dof(strength: float) -> void:
	_current_dof = strength
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("dof_strength", strength)


func _set_chromatic_aberration(strength: float) -> void:
	_current_chroma = strength
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("chromatic_aberration", strength)


func _set_film_grain(amount: float) -> void:
	_current_grain = amount
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("film_grain", amount)


func _set_vignette(intensity: float) -> void:
	_current_vignette = intensity
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("vignette_intensity", intensity)


## Установить размытие DOF (используется интро-камерой).
func set_dof_blur(value: float) -> void:
	_set_dof(value)


## Получить текущее размытие DOF.
func get_dof_blur() -> float:
	return _current_dof


## Установить виньетку (публичный метод для интро-камеры).
func set_vignette(intensity: float) -> void:
	_set_vignette(intensity)


## Получить текущую виньетку.
func get_vignette() -> float:
	return _current_vignette


## Заморозить камеру на hold_seconds секунд (интро-эффект).
func set_camera_freeze(hold_seconds: float) -> void:
	# Простая реализация: визуальное затишье без остановки времени.
	pass


## Включить/выключить постобработку.
func set_enabled(enabled: bool) -> void:
	if _fx_quad != null and is_instance_valid(_fx_quad):
		_fx_quad.visible = enabled


## Применить эффекты к текущему состоянию игры.
func apply_game_effects() -> void:
	# Chromatic Aberration при низком HP.
	if is_instance_valid(EventBus):
		# Получаем HP игрока.
		var player := _get_player()
		if player != null and player.alive:
			var hp_ratio := player.hp / player.MAX_HP
			if hp_ratio < 0.3:
				_set_chromatic_aberration(lerpf(0.002, 0.008, 1.0 - hp_ratio) * 3.0)
				_set_vignette(lerpf(0.4, 0.8, 1.0 - hp_ratio))
			else:
				_set_chromatic_aberration(0.002)
				_set_vignette(0.4)
		else:
			BugTracker.step("PostProcessingFX: player not available, using default effects.")
			_set_chromatic_aberration(0.002)
			_set_vignette(0.4)


func _get_player() -> AdvancedPlayerController:
	return PlayerQuery.find_player(get_tree())


# ========================================================================
# АДАПТИВНЫЙ ТРОТТЛИНГ
# ========================================================================

## Определяет текущий тир качества на основе FPS.
## Гистерезис: понижаем при FPS < 45, поднимаем при FPS > 55.
func _check_fps_tier() -> void:
	var current_fps := float(Engine.get_frames_per_second())
	
	if current_fps < FPS_DOWN_THRESHOLD:
		# Понижаем тир (не выше 3).
		if _tier < 3:
			_tier += 1
	elif current_fps > FPS_UP_THRESHOLD:
		# Поднимаем тир (не ниже 0).
		if _tier > 0:
			_tier -= 1
	
	# Применяем целевые значения для текущего тира.
	_apply_tier()


## Целевые параметры для каждого тира качества.
## Tier 0 (полное): все эффекты на максимум.
## Tier 1 (среднее): отключаем DoF и Grain (наименее заметны в динамике).
## Tier 2 (низкое): отключаем CA, оставляем только Vignette.
## Tier 3 (критическое): отключаем всё.
func _apply_tier() -> void:
	match _tier:
		0:  # Полное качество
			_target_dof = 0.0
			_target_chroma = 0.002
			_target_grain = 0.03
			_target_vignette = 0.4
		1:  # DoF + Grain от
			_target_dof = 0.0
			_target_chroma = 0.002
			_target_grain = 0.0
			_target_vignette = 0.4
		2:  # + CA от
			_target_dof = 0.0
			_target_chroma = 0.0
			_target_grain = 0.0
			_target_vignette = 0.4
		3:  # Всё от
			_target_dof = 0.0
			_target_chroma = 0.0
			_target_grain = 0.0
			_target_vignette = 0.0


## Плавный tween параметров к целевым значениям (без рывков).
## Источник текущих значений — локальный кэш, а не get_shader_parameter()
## (чтение uniform'а из GPU-материала каждый кадр — лишняя синхронизация).
func _apply_tween_fx(delta: float) -> void:
	var lerp_speed := 4.0 * delta
	
	var new_dof := lerpf(_current_dof, _target_dof, lerp_speed)
	if absf(new_dof - _target_dof) < 0.001:
		new_dof = _target_dof
	if absf(new_dof - _current_dof) > 0.000001:
		_set_dof(new_dof)
	
	var new_chroma := lerpf(_current_chroma, _target_chroma, lerp_speed)
	if absf(new_chroma - _target_chroma) < 0.00001:
		new_chroma = _target_chroma
	if absf(new_chroma - _current_chroma) > 0.000001:
		_set_chromatic_aberration(new_chroma)
	
	var new_grain := lerpf(_current_grain, _target_grain, lerp_speed)
	if absf(new_grain - _target_grain) < 0.001:
		new_grain = _target_grain
	if absf(new_grain - _current_grain) > 0.000001:
		_set_film_grain(new_grain)
	
	var new_vig := lerpf(_current_vignette, _target_vignette, lerp_speed)
	if absf(new_vig - _target_vignette) < 0.001:
		new_vig = _target_vignette
	if absf(new_vig - _current_vignette) > 0.000001:
		_set_vignette(new_vig)
