extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## БОЛОТО: ЛОКАЛЬНАЯ ДЫМКА (массовый тип, 1–2 квада на чанк).
##
## Решение по плану (volumetric fog запрещён — минус 30–40% FPS): дымка —
## два скрещённых квада с ШУМОВЫМ ОТСЕЧЕНИЕМ (alpha scissor), а не прозрачный
## материал. Стоимость: +1 draw call на вариант (до 3 на чанк), нет
## сортировки прозрачности и нет volumetric-прохода.
## Джиттер шума по UV ломает «плоский билборд», высотный градиент убирает
## резкую кромку у земли.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")

const MIST_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec4 mist_color : source_color = vec4(0.42, 0.5, 0.58, 0.28);
uniform float noise_scale = 3.0;
uniform float seed_value = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// Высотный градиент: у земли дымка плотнее, кверху растворяется.
	float vertical = smoothstep(0.0, 0.35, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	// Крупный шум по UV + сид: каждая плашка дымки уникальна.
	float n = hash(floor(UV * noise_scale * 12.0) + seed_value);
	ALBEDO = mist_color.rgb;
	ALPHA = mist_color.a * vertical * (0.55 + 0.45 * n);
	if (ALPHA < 0.06) {
		discard;   // отсечение вместо прозрачности — без сортировки
	}
}
"""


func build() -> void:
	var width: float = rng.randf_range(10.0, 16.0)
	var height: float = rng.randf_range(3.5, 5.5)
	var seed_value: float = rng.randf_range(0.0, 100.0)

	var shader := Shader.new()
	shader.code = MIST_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("seed_value", seed_value)

	var quad := QuadMesh.new()
	quad.size = Vector2(width, height)

	# Два скрещённых квада: дымка читается с любого направления.
	# Материал — через material_override (тогда склейка по материалу работает).
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.name = "Mist%d" % i
		mi.mesh = quad
		mi.material_override = material
		mi.position.y = height * 0.5
		mi.rotation_degrees.y = float(i) * 90.0 + rng.randf_range(-12.0, 12.0)		# Дымка не пишет глубину и не отбрасывает тень — только рисуется.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
