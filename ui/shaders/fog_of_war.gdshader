shader_type canvas_item;
// ============================================================================
// FOG OF WAR — туман войны карты: маска разведанного (R8), мягкий край.
// ============================================================================

uniform sampler2D mask_tex : filter_linear;
uniform vec4 fog_color : source_color = vec4(1.0);
uniform float softness : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	float revealed = texture(mask_tex, UV).r;
	float fog = 1.0 - smoothstep(0.05, 0.05 + softness, revealed);
	COLOR = vec4(fog_color.rgb, fog * fog_color.a);
}
