extends RefCounted
class_name ProceduralShaderLibrary

## ============================================================================
# ProceduralShaderLibrary — Шейдеры неба, ландшафта, травы, воды, каустики
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Собирает ShaderMaterial из
## процедурного GLSL-кода без внешних .gdshader-файлов.
## Зависимости: ProceduralTextureFactory, FieldWorldData.
## ============================================================================

var sky_material: ShaderMaterial
var terrain_material: ShaderMaterial
var grass_material: ShaderMaterial
var flower_material: ShaderMaterial
var leaf_material: ShaderMaterial
var water_material: ShaderMaterial
var lens_post_material: ShaderMaterial
var rock_material: StandardMaterial3D
var wood_material: StandardMaterial3D
var bark_material: StandardMaterial3D
var test_pad_material: StandardMaterial3D
var beacon_crystal_material: StandardMaterial3D
var lantern_glow_material: StandardMaterial3D
var lens_post_material: ShaderMaterial

func _init(tex: ProceduralTextureFactory, world_data: FieldWorldData) -> void:
	_build_sky_material()
	_build_terrain_material(tex, world_data)
	_build_grass_material()
	_build_flower_material()
	_build_leaf_material(tex)
	_build_water_material(tex, world_data)
	_build_lens_post_material()
	_build_prop_materials(tex)


## Физически-вдохновлённый шейдер неба с облаками FBM, рассеянием Ми и звёздами
func _build_sky_material() -> void:
	var shader: Shader = Shader.new()
	shader.code = """
shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.16, 0.42, 0.84);
uniform vec3 sky_horizon_color : source_color = vec3(0.64, 0.79, 0.94);
uniform vec3 ground_color : source_color = vec3(0.16, 0.20, 0.14);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.25;
uniform float cloud_darkness : hint_range(0.0, 1.0) = 0.0;
uniform float star_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_clouds(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.07 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	float horizon_t = pow(1.0 - clamp(abs(y), 0.0, 1.0), 3.2);
	vec3 col = mix(sky_top_color, sky_horizon_color, horizon_t);

	if (y < 0.0) {
		col = mix(sky_horizon_color * 0.75, ground_color, clamp(-y * 3.5, 0.0, 1.0));
	} else {
		if (LIGHT0_ENABLED) {
			float sun_cos = max(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0);
			float mie_halo = pow(sun_cos, 12.0) * 0.35 + pow(sun_cos, 96.0) * 0.85;
			float sun_disc = smoothstep(0.9992, 0.9997, sun_cos);
			col += LIGHT0_COLOR * (mie_halo + sun_disc * 3.5) * (1.0 - cloud_darkness * 0.75);
		}

		vec2 cloud_uv = dir.xz / (y + 0.18) * 1.35 + wind_dir * TIME * 0.018;
		float n = fbm_clouds(cloud_uv);
		float thresh = mix(0.68, 0.32, cloud_cover);
		float cloud_alpha = smoothstep(thresh, thresh + 0.24, n) * smoothstep(0.02, 0.22, y);
		vec3 cloud_lit = mix(vec3(0.98, 0.97, 0.95), sky_horizon_color * 1.1, 0.25);
		vec3 cloud_shadow = mix(vec3(0.32, 0.36, 0.44), sky_top_color * 0.45, 0.35);
		vec3 cloud_col = mix(cloud_lit, cloud_shadow, cloud_darkness * 0.85 + (1.0 - n) * 0.25);
		col = mix(col, cloud_col, cloud_alpha * 0.88);

		if (star_intensity > 0.02) {
			vec2 star_cell = floor(dir.xz / (y + 0.35) * 140.0);
			float s = hash21(star_cell);
			if (s > 0.991) {
				float twinkle = 0.65 + 0.35 * sin(TIME * 2.5 + s * 100.0);
				col += vec3(0.85, 0.90, 1.0) * twinkle * star_intensity * (1.0 - cloud_alpha) * smoothstep(0.08, 0.4, y);
			}
		}
	}

	COLOR = col;
}
"""
	sky_material = ShaderMaterial.new()
	sky_material.shader = shader


## Трипланарный ландшафтный шейдер с height-сплетингом и лужами от дождя
func _build_terrain_material(tex: ProceduralTextureFactory, wd: FieldWorldData) -> void:
	var shader: Shader = Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grid_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float water_level = -1.35;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec2 arena_center = vec2(26.0, -18.0);
uniform float arena_radius = 14.0;
uniform vec3 player_pos = vec3(0.0);

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_path_mask;
varying float v_moisture;

vec4 sample_triplanar(sampler2D samp, vec3 wp, vec3 wn, float scale) {
	vec3 blend = abs(wn);
	blend = pow(blend, vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	vec4 cx = texture(samp, wp.zy * scale);
	vec4 cy = texture(samp, wp.xz * scale);
	vec4 cz = texture(samp, wp.xy * scale);
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

float height_blend(float h_a, float h_b, float factor) {
	float depth = 0.22;
	float ma = max(h_a + (1.0 - factor), h_b + factor) - depth;
	float b0 = max(h_a + (1.0 - factor) - ma, 0.0);
	float b1 = max(h_b + factor - ma, 0.0);
	return b1 / max(b0 + b1, 0.0001);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_path_mask = COLOR.r;
	v_moisture = COLOR.g;
}
"""
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = shader
	terrain_material.set_shader_parameter("grass_tex", tex.grass_tex)
	terrain_material.set_shader_parameter("grass_nrm", tex.grass_nrm)
	terrain_material.set_shader_parameter("dirt_tex", tex.dirt_tex)
	terrain_material.set_shader_parameter("dirt_nrm", tex.dirt_nrm)
	terrain_material.set_shader_parameter("rock_tex", tex.rock_tex)
	terrain_material.set_shader_parameter("rock_nrm", tex.rock_nrm)
	terrain_material.set_shader_parameter("grid_tex", tex.grid_tex)
	terrain_material.set_shader_parameter("water_level", wd.water_level)
	terrain_material.set_shader_parameter("arena_center", wd.test_arena_center)
	terrain_material.set_shader_parameter("arena_radius", wd.test_arena_radius)