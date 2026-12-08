shader_type canvas_item;
// ============================================================================
// SNOWFALL — снегопад в три слоя параллакса для фона меню.
// Слой 1: мелкий быстрый снег, слой 2: средний, слой 3: крупный медленный.
// Дрожание по X — синусоида со своей фазой у каждой снежинки.
// Края экрана не «протекают»: UV заворачивается через fract().
// ============================================================================

uniform vec4 snow_color : source_color = vec4(0.86, 0.94, 1.0, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.55;
uniform float fall_speed : hint_range(0.0, 3.0) = 0.35;
uniform float wind : hint_range(-1.0, 1.0) = 0.12;
uniform float flicker : hint_range(0.0, 1.0) = 0.25;

// Хеш для псевдослучайных позиций снежинок.
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Один слой снега. scale — размер ячейки, speed — множитель скорости,
// size — радиус снежинки, alpha — прозрачность слоя.
float snow_layer(vec2 uv, float time, float scale, float speed, float size, float alpha) {
	vec2 grid = uv * scale;
	// Дрейф вниз и вбок; fract() заворачивает координаты, поэтому швов нет.
	grid.y += time * speed * fall_speed;
	grid.x += time * wind * speed * 0.5;

	vec2 cell = floor(grid);
	vec2 local = fract(grid) - 0.5;

	// Своя позиция и фаза у каждой снежинки.
	float rnd = hash21(cell);
	float phase = rnd * 6.2831;
	local.x += sin(time * 1.7 + phase) * 0.18;
	local.y += cos(time * 1.1 + phase) * 0.08;

	// Плотность: часть ячеек пустая.
	float present = step(1.0 - density, hash21(cell + 17.0));
	float d = length(local);
	float flake = smoothstep(size, 0.0, d) * present;

	// Мерцание яркости.
	float twinkle = 1.0 - flicker * (0.5 + 0.5 * sin(time * 3.0 + phase * 2.0));
	return flake * alpha * twinkle;
}

void fragment() {
	vec2 uv = UV;
	float t = TIME;

	// Три слоя: мелкий быстрый, средний, крупный медленный.
	float small = snow_layer(uv, t, 90.0, 1.6, 0.10, 0.55);
	float medium = snow_layer(uv + vec2(0.37, 0.11), t, 45.0, 1.0, 0.14, 0.75);
	float large = snow_layer(uv + vec2(0.71, 0.53), t, 22.0, 0.55, 0.18, 0.95);

	float total = clamp(small + medium + large, 0.0, 1.0);
	COLOR = vec4(snow_color.rgb, snow_color.a * total);
}
