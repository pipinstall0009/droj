shader_type canvas_item;
// ============================================================================
// TEMPERATURE RING — кольцо температуры: ледяная дуга заполнения, иней по
// внешней кромке, критическая пульсация от ui_time (работает в паузе).
// ============================================================================

uniform float fill01 : hint_range(0.0, 1.0) = 1.0;
uniform float frost_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float critical : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ring_color : source_color = vec4(1.0);
uniform vec4 ring_bg_color : source_color = vec4(1.0);
uniform vec4 frost_tint : source_color = vec4(1.0);
uniform vec4 danger_color : source_color = vec4(1.0);
uniform float thickness_px = 6.0;
uniform float size_px = 96.0;
uniform float ui_time = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * size_px;
	float dist = length(p);
	float radius = size_px * 0.5 - thickness_px * 1.5;
	float band = 1.0 - smoothstep(thickness_px * 0.5 - 1.0, thickness_px * 0.5 + 1.0, abs(dist - radius));
	if (band <= 0.0) {
		discard;
	}
	// Угол от верхней точки по часовой стрелке, 0..1.
	float ang = atan(p.x, -p.y) / 6.2831853 + 0.5;
	float filled = step(ang, fill01);
	float pulse = 1.0 + critical * 0.35 * sin(ui_time * 5.0);
	vec4 fill_col = mix(danger_color, ring_color, smoothstep(0.0, 0.35, fill01)) * pulse;
	vec4 col = mix(ring_bg_color, fill_col, filled);
	// Иней наползает на кольцо снаружи при похолодании.
	float n = vnoise(UV * 18.0);
	float frost = frost_intensity * smoothstep(radius - thickness_px, radius + thickness_px * 1.5, dist + (n - 0.5) * 6.0);
	col.rgb = mix(col.rgb, frost_tint.rgb, frost * 0.8);
	// Маркер конца дуги.
	float tip_ang = fill01 * 6.2831853 - 3.1415926;
	vec2 tip = vec2(sin(tip_ang), -cos(tip_ang)) * radius;
	float tip_dot = 1.0 - smoothstep(2.0, 4.0, length(p - tip));
	col.rgb = mix(col.rgb, frost_tint.rgb, tip_dot);
	COLOR = vec4(col.rgb, band * col.a);
}
