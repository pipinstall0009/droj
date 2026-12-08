shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;

// ============================================================================
// POST PROCESS — полноэкранный постпроцесс на кваде перед камерой.
// Godot 4: SCREEN_TEXTURE удалён. Кадр читается через uniform с
// hint_screen_texture. SCREEN_UV остаётся встроенным и доступен во fragment.
// ============================================================================

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform float dof_strength : hint_range(0.0, 1.0) = 0.0;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.002;
uniform float film_grain : hint_range(0.0, 0.1) = 0.03;
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.4;

void fragment() {
	// Клампим UV у краёв: при сэмплировании за границей экрана (аберрация,
	// DoF-смещения) repeat_disable иначе даёт кровотечение текстуры на Vulkan.
	vec2 screen_uv = clamp(SCREEN_UV, vec2(0.0), vec2(1.0));
	vec3 color = texture(screen_tex, screen_uv).rgb;

	// Размер экранной текстуры: SCREEN_PIXEL_SIZE доступен только в vertex,
	// поэтому во fragment берём размер из сэмплера.
	vec2 screen_size = vec2(textureSize(screen_tex, 0));
	vec2 texel = 1.0 / max(screen_size, vec2(1.0));

	vec2 center = screen_uv - vec2(0.5);
	float dist = length(center);

	// Хроматическая аберрация: разводим каналы по радиусу от центра.
	if (chromatic_aberration > 0.0) {
		vec2 offset = center * chromatic_aberration * dist * 4.0;
		float r = texture(screen_tex, screen_uv + offset).r;
		float b = texture(screen_tex, screen_uv - offset).b;
		color.r = mix(color.r, r, 0.85);
		color.b = mix(color.b, b, 0.85);
	}

	// DoF (упрощённый): лёгкое размытие по краям кадра.
	if (dof_strength > 0.0) {
		vec2 px = texel * 2.0;
		vec3 blur_color = texture(screen_tex, screen_uv + vec2(px.x, 0.0)).rgb
			+ texture(screen_tex, screen_uv - vec2(px.x, 0.0)).rgb
			+ texture(screen_tex, screen_uv + vec2(0.0, px.y)).rgb
			+ texture(screen_tex, screen_uv - vec2(0.0, px.y)).rgb;
		blur_color *= 0.25;
		float blur = smoothstep(0.4, 0.8, dist) * dof_strength;
		color = mix(color, blur_color, blur);
	}

	// Зерно плёнки.
	if (film_grain > 0.0) {
		float grain = (fract(sin(dot(screen_uv / max(texel, vec2(0.0001)), vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * film_grain;
		color += grain;
	}

	// Виньетка.
	if (vignette_intensity > 0.0) {
		float vignette = smoothstep(0.7, 0.3, dist) * vignette_intensity;
		color *= 1.0 - vignette;
	}

	ALBEDO = color;
	ALPHA = 1.0;
}
