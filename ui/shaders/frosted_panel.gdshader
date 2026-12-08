shader_type canvas_item;
// ============================================================================
// FROSTED PANEL — «матовое стекло»: размытие фона (9 сэмплов по мипам),
// затемнение, SDF-скругление, ледяная кромка и шумовой иней по краям.
// blur_strength = 0 — дешёвый режим без размытия (слоты, тултип).
// ============================================================================

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_strength : hint_range(0.0, 1.0) = 1.0;
uniform float blur_radius_px = 3.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float darkening : hint_range(0.0, 1.0) = 0.35;
uniform vec2 panel_size = vec2(256.0, 256.0);
uniform float corner_radius_px = 8.0;
uniform float edge_width_px = 1.0;
uniform vec4 edge_color : source_color = vec4(1.0);
uniform float frost_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 frost_tint : source_color = vec4(1.0);
uniform float frost_scale = 9.0;
uniform float ui_time = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.1;
		a *= 0.5;
	}
	return v;
}

// SDF скруглённого прямоугольника в пикселях панели.
float sdf_rounded(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + vec2(r);
	return length(max(q, vec2(0.0))) - r;
}

void fragment() {
	vec2 px = (UV - 0.5) * panel_size;
	float d = sdf_rounded(px, panel_size * 0.5, corner_radius_px);
	float mask = 1.0 - smoothstep(-1.0, 1.0, d);
	if (mask <= 0.0) {
		discard;
	}
	// 9-сэмпловое ядро по мипам экранной текстуры.
	vec3 bg = vec3(0.0);
	if (blur_strength > 0.001) {
		vec2 o = SCREEN_PIXEL_SIZE * blur_radius_px;
		bg += textureLod(screen_tex, SCREEN_UV, 2.0).rgb * 0.2;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(o.x, 0.0), 2.0).rgb * 0.1;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(-o.x, 0.0), 2.0).rgb * 0.1;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(0.0, o.y), 2.0).rgb * 0.1;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(0.0, -o.y), 2.0).rgb * 0.1;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(o.x, o.y) * 0.7, 2.0).rgb * 0.1;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(-o.x, o.y) * 0.7, 2.0).rgb * 0.1;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(o.x, -o.y) * 0.7, 2.0).rgb * 0.1;
		bg += textureLod(screen_tex, SCREEN_UV + vec2(-o.x, -o.y) * 0.7, 2.0).rgb * 0.1;
	}
	vec3 col = mix(bg, tint.rgb, tint.a) * (1.0 - darkening * blur_strength);
	// Ледяная кромка фиксированной толщины на любом размере.
	float edge = 1.0 - smoothstep(0.0, edge_width_px, abs(d + edge_width_px * 0.5));
	col = mix(col, edge_color.rgb, edge * edge_color.a);
	// Иней расползается от кромки внутрь с ростом frost_intensity.
	float inward = -d;
	float n = fbm(UV * frost_scale);
	float frontier = frost_intensity * min(panel_size.x, panel_size.y) * 0.35;
	float frost = smoothstep(frontier + 6.0, frontier - 2.0, inward + (n - 0.5) * 14.0) * frost_intensity;
	float sparkle = step(0.985, hash(floor(UV * frost_scale * 12.0))) * (0.5 + 0.5 * sin(ui_time * 2.0 + n * 40.0));
	col = mix(col, frost_tint.rgb, clamp(frost * 0.7 + sparkle * frost, 0.0, 1.0));
	COLOR = vec4(col, mask * max(tint.a, 0.85));
}
