shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Вершинный шейдер ветра: плавно качает кроны деревьев и траву.
// Амплитуда растёт с высотой вершины — низ остаётся на месте, верх «дышит».

uniform vec3 albedo : source_color = vec3(0.1, 0.18, 0.11);
uniform float wind_strength : hint_range(0.0, 0.5) = 0.12;
uniform float wind_frequency : hint_range(0.0, 4.0) = 1.5;

void vertex() {
	float h = clamp(VERTEX.y / 3.5, 0.0, 1.0);
	float phase = TIME * wind_frequency + VERTEX.y * 0.7 + float(INSTANCE_ID) * 1.31;
	VERTEX.x += sin(phase) * wind_strength * h;
	VERTEX.z += cos(phase * 0.83 + 1.7) * wind_strength * 0.7 * h;
}

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = 0.92;
}