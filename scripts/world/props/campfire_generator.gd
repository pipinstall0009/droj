extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## КОСТЁР — композиция примитивов: камни по кругу, поленья крест-накрест,
## тлеющий центр с тёплым emission.
## Источники света — часть 3 (система освещения), здесь только свечение.
## ============================================================================

func build() -> void:
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -0.05         # чуть вмят в снег
	add_child(body)

	var stone_count: int = rng.randi_range(5, 6)
	for i in stone_count:
		var angle: float = TAU * float(i) / float(stone_count) + rng.randf_range(-0.1, 0.1)
		var stone := MeshInstance3D.new()
		stone.name = "Stone%d" % i
		var mesh := SphereMesh.new()
		mesh.radius = rng.randf_range(0.13, 0.18)
		mesh.height = mesh.radius * 1.6
		mesh.radial_segments = 6
		mesh.rings = 3
		stone.mesh = mesh
		stone.material_override = make_material(pick_color(Palette.STONE))
		stone.position = Vector3(cos(angle) * 0.55, 0.08, sin(angle) * 0.55)
		body.add_child(stone)

	for i in 3:
		var log := MeshInstance3D.new()
		log.name = "Log%d" % i
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.06
		mesh.bottom_radius = 0.07
		mesh.height = 0.85
		mesh.radial_segments = 7
		log.mesh = mesh
		log.material_override = make_material(pick_color(Palette.WOOD_DARK))
		log.rotation = Vector3(PI * 0.5, float(i) * 1.05, 0.0)
		log.position = Vector3(0.0, 0.12, 0.0)
		body.add_child(log)

	var ember := MeshInstance3D.new()
	ember.name = "Ember"
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.14
	ember_mesh.height = 0.2
	ember_mesh.radial_segments = 6
	ember_mesh.rings = 3
	ember.mesh = ember_mesh
	ember.material_override = make_material(Palette.EMBER, Palette.WARM_LIGHT, 2.2)
	ember.position.y = 0.1
	body.add_child(ember)

	add_snow_drifts(self, 1.0)
