shader_type canvas_item;
// ============================================================================
// FROST OVERLAY — полноэкранный иней: единый визуальный язык с панелями.
// intensity 0 — чисто, 1 — экран почти во льду (критическое переохлаждение).
// ============================================================================

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 frost_tint : source_color = vec4(1.0);
uniform float noise_scale = 5.0;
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

void fragment() {
	float d = distance(UV, vec2(0.5)) * 1.414;
	float n = fbm(UV * noise_scale);
	float frontier = mix(1.25, 0.2, intensity);
	float frost = smoothstep(frontier, frontier + 0.3, d + (n - 0.5) * 0.35);
	float crystals = step(0.988, hash(floor(UV * noise_scale * 16.0)))
		* (0.5 + 0.5 * sin(ui_time * 1.6 + n * 50.0));
	float a = frost * intensity * 0.85 + crystals * intensity * 0.4;
	COLOR = vec4(frost_tint.rgb, clamp(a, 0.0, 0.95));
}
