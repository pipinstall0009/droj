shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float frost_intensity : hint_range(0.0, 1.0) = 0.6;
uniform float time : hint_range(0.0, 1000.0) = 0.0;

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)),
			 dot(p, vec3(269.5, 183.3, 246.1)),
			 dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

void fragment() {
	vec2 uv = UV * 8.0;
	vec3 p = vec3(uv, time * 0.1);

	// Морозные кристаллы через ruido
	float f = 0.0;
	f += 0.5 * abs(sin(uv.x * 10.0 + hash3(p + vec3(0, 0, 0)).x * 5.0));
	f += 0.25 * abs(sin(uv.y * 10.0 + hash3(p + vec3(1, 0, 0)).y * 5.0));
	f += 0.125 * abs(sin((uv.x + uv.y) * 8.0 + hash3(p + vec3(0, 1, 0)).z * 5.0));

	f = smoothstep(0.4, 0.8, f * frost_intensity);

	vec3 frost_color = vec3(0.7, 0.85, 1.0);

	ALBEDO = frost_color;
	ALPHA = f;
}
