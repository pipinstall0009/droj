extends RefCounted
class_name WinterWorldServices


static func build_environment(owner: Node3D) -> void:
	var env_node := WorldEnvironment.new()
	env_node.name = "WinterEnvironment"
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.28, 0.42)
	sky_mat.sky_horizon_color = Color(0.62, 0.68, 0.8)
	sky_mat.sky_curve = 0.12
	sky_mat.sky_energy_multiplier = 0.85
	sky_mat.ground_bottom_color = Color(0.72, 0.78, 0.88)
	sky_mat.ground_horizon_color = Color(0.6, 0.66, 0.78)
	sky_mat.sun_angle_max = 10.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.background_sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0032
	env.fog_light_color = Color(0.72, 0.78, 0.9)
	env.fog_sky_affect = 0.0
	env.sdfgi_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 0.9
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env_node.environment = env
	owner.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.name = "WinterSun"
	sun.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
	sun.light_color = Color(0.86, 0.9, 1.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	owner.add_child(sun)


static func build_bounds(owner: Node3D, world_size: float) -> void:
	var half: float = world_size * 0.5
	for axis in 2:
		for sign_side in [-1.0, 1.0]:
			var wall := StaticBody3D.new()
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(2.0, 4.0, world_size) if axis == 0 else Vector3(world_size, 4.0, 2.0)
			col.shape = box
			col.position = Vector3(sign_side * (half - 1.0), 2.0, 0.0) if axis == 0 \
				else Vector3(0.0, 2.0, sign_side * (half - 1.0))
			wall.add_child(col)
			owner.add_child(wall)


static func build_navigation_region(owner: Node3D) -> void:
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.agent_radius = 0.6
	nav_mesh.agent_height = 1.8
	nav_mesh.agent_max_climb = 0.6
	nav_mesh.cell_size = 0.3
	nav_mesh.cell_height = 0.3
	var source_data := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, source_data, owner)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source_data)
	region.navigation_mesh = nav_mesh
	owner.add_child(region)


static func build_snowfall(owner: Node3D, player_position: Vector3) -> GPUParticles3D:
	var snow := GPUParticles3D.new()
	snow.name = "Snowfall"
	snow.amount = 320
	snow.lifetime = 7.0
	snow.preprocess = 3.0
	snow.visibility_aabb = AABB(Vector3(-45.0, -20.0, -45.0), Vector3(90.0, 40.0, 90.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(32.0, 10.0, 32.0)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 10.0
	pm.gravity = Vector3(0.0, -2.2, 0.0)
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.4
	pm.scale_min = 0.4
	pm.scale_max = 0.9
	pm.color = Color(1.0, 1.0, 1.0, 0.9)
	snow.process_material = pm
	var flake := QuadMesh.new()
	flake.size = Vector2(0.075, 0.075)
	var flake_mat := StandardMaterial3D.new()
	flake_mat.albedo_color = Color(0.95, 0.97, 1.0)
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flake_mat.vertex_color_use_as_albedo = true
	flake.material = flake_mat
	snow.draw_pass_1 = flake
	snow.local_coords = false
	owner.add_child(snow)
	snow.global_position = player_position + Vector3(0.0, 14.0, 0.0)
	return snow


static func build_hint_ui(owner: Node3D) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	var label := Label.new()
	label.text = "ЗИМНИЙ БИОМ 500×500 · WASD — идти · Мышь — обзор · Esc — курсор · Ctrl+R — заново"
	label.position = Vector2(24.0, 18.0)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	owner.add_child(layer)
