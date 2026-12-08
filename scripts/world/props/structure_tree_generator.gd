extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ДЕРЕВО — ель в снегу.
## Крона из 3–5 сфер ярусами (каждый ярус меньше и выше, со случайным
## смещением), ствол — сужающийся CylinderMesh на 7–10 гранях («рубленый»).
## ============================================================================

func build() -> void:
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -0.25          # утоплено в снег
	add_child(body)

	var trunk_height: float = rng.randf_range(1.5, 2.1)
	var trunk := MeshInstance3D.new()
	trunk.name = "Trunk"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.17
	cyl.height = trunk_height
	cyl.radial_segments = rng.randi_range(7, 10)
	trunk.mesh = cyl
	trunk.material_override = make_material(pick_color(Palette.WOOD_DARK))
	trunk.position.y = trunk_height * 0.5
	body.add_child(trunk)

	var tiers: int = rng.randi_range(3, 5)
	var base_radius: float = rng.randf_range(0.7, 0.95)
	var top_y: float = trunk_height
	var top_radius: float = base_radius
	# Одна краска кроны на всё дерево: ярусы могут быть склеены в одну
	# поверхность (2b-lite: 4 draw call → 2), пока остаются различимыми
	# по варианту — цвет выбирается один раз на дерево.
	var crown_material: StandardMaterial3D = make_material(pick_color(Palette.PINE))

	for tier in tiers:
		var f: float = float(tier) / float(maxi(tiers - 1, 1))
		var radius: float = base_radius * (1.0 - f * 0.55)
		var y: float = trunk_height * 0.72 + f * base_radius * 2.0
		var blob := MeshInstance3D.new()
		blob.name = "Crown%d" % tier
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 1.75
		mesh.radial_segments = 7
		mesh.rings = 4
		blob.mesh = mesh
		blob.material_override = crown_material
		blob.position = Vector3(
			rng.randf_range(-0.16, 0.16) * (1.0 - f * 0.6),
			y,
			rng.randf_range(-0.16, 0.16) * (1.0 - f * 0.6)
		)
		body.add_child(blob)
		top_y = y + radius * 0.72
		top_radius = radius

	add_snow_cap(body, top_radius, top_radius, top_y)
	add_snow_drifts(self, 0.9)
