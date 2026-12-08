shader_type canvas_item;
// ============================================================================
// PULSE — постоянные эффекты только шейдером (живут в паузе и slow-mo).
// mode 0 = критический пульс, mode 1 = «дыхание».
// ============================================================================

uniform float mode : hint_range(0.0, 1.0) = 0.0;
uniform float amount : hint_range(0.0, 1.0) = 0.4;
uniform float speed = 5.0;
uniform float ui_time = 0.0;

void fragment() {
	float wave = sin(ui_time * speed) * 0.5 + 0.5;
	float k = mix(1.0 - amount + amount * wave, 1.0 - amount * 0.5 + amount * 0.5 * wave, mode);
	COLOR = vec4(COLOR.rgb * k, COLOR.a * mix(1.0, 0.75 + 0.25 * wave, mode));
}
