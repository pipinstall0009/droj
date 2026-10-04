class_name PostProcessingFX
extends Node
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

var _fx_quad: MeshInstance3D
var _fx_shader_material: ShaderMaterial


## Расстояние от камеры до полноэкранного квада постпроцесса.
## Должно быть в пределах near/far, иначе квад отсечётся.
const QUAD_DISTANCE := 0.5

var _camera: Camera3D = null

func _ready() -> void:
	_setup_post_processing()
	# Камера может появиться позже (создаётся в world.gd), поэтому
	# подключаем квад к ней с небольшой задержкой.
	_try_attach_to_camera()
	set_process(true)
	BugTracker.step("PostProcessingFX ready. Effects: DoF/Chromatic/FilmGrain/Vignette.")


func _process(_delta: float) -> void:
	if _fx_quad == null:
		return
	# Пока квад не подвешен к камере — держим его выключенным.
	var attached: bool = _fx_quad.get_parent() is Camera3D
	_fx_quad.visible = attached
	if not attached:
		_try_attach_to_camera()
	elif _camera == null or not is_instance_valid(_camera):
		_try_attach_to_camera()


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
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform float dof_strength : hint_range(0.0, 1.0) = 0.0;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.002;
uniform float film_grain : hint_range(0.0, 0.1) = 0.03;
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.4;

void fragment() {
	// UV квада -> координаты экрана.
	vec2 screen_uv = UV;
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
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("dof_strength", strength)


func _set_chromatic_aberration(strength: float) -> void:
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("chromatic_aberration", strength)


func _set_film_grain(amount: float) -> void:
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("film_grain", amount)


func _set_vignette(intensity: float) -> void:
	if _fx_shader_material != null:
		_fx_shader_material.set_shader_parameter("vignette_intensity", intensity)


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
			_set_chromatic_aberration(0.002)
			_set_vignette(0.4)


func _get_player() -> AdvancedPlayerController:
	for node in get_tree().get_nodes_in_group("player"):
		if node is AdvancedPlayerController:
			return node
	return null
