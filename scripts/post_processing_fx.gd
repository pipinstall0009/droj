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

var _canvas_layer: CanvasLayer
var _fx_quad: MeshInstance3D
var _fx_shader_material: ShaderMaterial


func _ready() -> void:
	_setup_post_processing()
	BugTracker.step("PostProcessingFX ready. Effects: DoF/Chromatic/FilmGrain/Vignette.")


func _setup_post_processing() -> void:
	# Создаём CanvasLayer для постобработки.
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.name = "PostProcessing"
	_canvas_layer.layer = 99  # поверх всего
	add_child(_canvas_layer)
	
	# Создаём полноэкранный Quad для шейдера.
	var viewport := get_viewport()
	var vp_rect := viewport.get_visible_rect()
	
	var quad_mesh := PlaneMesh.new()
	quad_mesh.size = vp_rect.size
	quad_mesh.subdivide_depth = 1
	
	_fx_shader_material = ShaderMaterial.new()
	_fx_shader_material.shader = _load_or_create_postprocess_shader()
	quad_mesh.material = _fx_shader_material
	
	_fx_quad = MeshInstance3D.new()
	_fx_quad.mesh = quad_mesh
	_fx_quad.position.z = -10.0
	_fx_quad.cull_mask = 0  # не рендерится в основную сцену
	_canvas_layer.add_child(_fx_quad)
	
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
shader_type canvas_item;

uniform float dof_focus : hint_range(0.0, 100.0) = 10.0;
uniform float dof_strength : hint_range(0.0, 1.0) = 0.0;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.002;
uniform float film_grain : hint_range(0.0, 0.1) = 0.03;
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.4;

void fragment() {
	vec4 color = texture(TEXTURE, UV);
	
	// Chromatic Aberration.
	if (chromatic_aberration > 0.0) {
		vec2 center = UV - 0.5;
		float dist = length(center);
		vec2 offset = center * chromatic_aberration * dist;
		
		float r = texture(TEXTURE, UV + offset).r;
		float g = color.g;
		float b = texture(TEXTURE, UV - offset).b;
		
		color = vec4(r, g, b, color.a);
	}
	
	// Film Grain.
	if (film_grain > 0.0) {
		float grain = (rand(UV + FRAGCOORD.xy) - 0.5) * film_grain;
		color.rgb += grain;
	}
	
	// Vignette.
	if (vignette_intensity > 0.0) {
		float dist = length(UV - 0.5);
		float vignette = smoothstep(0.7, 0.3, dist) * vignette_intensity;
		color.rgb *= 1.0 - vignette;
	}
	
	// DoF (упрощённый).
	if (dof_strength > 0.0) {
		// В реальной игре здесь нужен буфер глубины.
		// Пока просто размытие по краям.
		float dist = length(UV - 0.5);
		float blur = smoothstep(0.4, 0.7, dist) * dof_strength;
		vec4 blur_color = textureLod(TEXTURE, UV, blur * 4.0);
		color = mix(color, blur_color, blur);
	}
	
	// Цветокоррекция (тёплые тени, холодные света).
	color.rgb = pow(color.rgb, vec3(0.95, 1.0, 1.05));
	
	// ACES tonemapping (повторный).
	vec3 x = color.rgb;
	vec3 a = x * (x + 0.15) - 0.10;
	vec3 b = x * (0.90) - 0.12;
	color.rgb = clamp((a + b) / (a - b + 0.0001), 0.0, 1.0);
	
	OUTPUT = color;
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
	if _canvas_layer != null:
		_canvas_layer.visible = enabled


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
		return node as AdvancedPlayerController
	return null
