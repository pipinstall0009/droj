extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ФОНАРЬ — столб, тёплая плашка с emission и снежная шапка.
## OmniLight сюда НЕ входит: свет ставит стример чанков по бюджету (не
## каждая копия должна тащить за собой источник света).
## ============================================================================

func build() -> void:
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -0.2          # утоплен в снег
	add_child(body)

	var post := MeshInstance3D.new()
	post.name = "Post"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.08
	cyl.height = 2.0
	cyl.radial_segments = 7
	post.mesh = cyl
	post.material_override = make_material(pick_color(Palette.WOOD_DARK))
	post.position.y = 1.0
	body.add_child(post)

	# Тёплая плашка: единственное светящееся пятно фонаря (Glow её подхватит).
	var head := MeshInstance3D.new()
	head.name = "Head"
	var box := BoxMesh.new()
	box.size = Vector3(0.26, 0.3, 0.26)
	head.mesh = box
	head.material_override = make_material(Palette.WARM_LIGHT, Palette.WARM_LIGHT, 2.0)
	head.position.y = 2.12
	body.add_child(head)

	var cap := MeshInstance3D.new()
	cap.name = "Cap"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.34, 0.16, 0.34)
	cap.mesh = prism
	cap.material_override = make_material(pick_color(Palette.WOOD_DARK))
	cap.position.y = 2.35
	body.add_child(cap)

	add_snow_cap(body, 0.2, 0.2, 2.42)
	add_snow_drifts(self, 0.6)
