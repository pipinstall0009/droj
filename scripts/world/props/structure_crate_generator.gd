extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ЯЩИК и БОЧКА (variant: &"crate" | &"barrel").
## Ящик — чёткая коробка с плашкой; бочка — на 9 гранях с джиттером вершин
## (0.05 м) и каменными обручами.
## ============================================================================

var variant: StringName = &"crate"

func build() -> void:
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -0.22         # утоплено в снег
	add_child(body)
	match variant:
		&"barrel":
			_build_barrel(body)
		_:
			_build_crate(body)
	add_snow_drifts(self, 0.75)


func _build_crate(body: Node3D) -> void:
	var crate := MeshInstance3D.new()
	crate.name = "Crate"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.68, 0.68, 0.68)
	crate.mesh = mesh
	crate.material_override = make_material(pick_color(Palette.WOOD_LIGHT))
	crate.position.y = 0.34
	body.add_child(crate)

	# Тёмная плашка сверху: ящик читается как ящик, а не как голый куб.
	var plank := MeshInstance3D.new()
	plank.name = "Plank"
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(0.7, 0.06, 0.16)
	plank.mesh = plank_mesh
	plank.material_override = make_material(pick_color(Palette.WOOD_DARK))
	plank.position.y = 0.69
	body.add_child(plank)

	add_snow_cap(body, 0.36, 0.36, 0.74)


func _build_barrel(body: Node3D) -> void:
	var barrel := MeshInstance3D.new()
	barrel.name = "Barrel"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.3
	mesh.bottom_radius = 0.3
	mesh.height = 0.9
	mesh.radial_segments = 9
	barrel.mesh = mesh
	barrel.material_override = make_material(pick_color(Palette.WOOD_DARK))
	barrel.position.y = 0.45
	body.add_child(barrel)
	jitter_primitive(barrel, 0.05)

	for i in 2:
		var hoop := MeshInstance3D.new()
		hoop.name = "Hoop%d" % i
		var hoop_mesh := CylinderMesh.new()
		hoop_mesh.top_radius = 0.34
		hoop_mesh.bottom_radius = 0.34
		hoop_mesh.height = 0.06
		hoop_mesh.radial_segments = 9
		hoop.mesh = hoop_mesh
		hoop.material_override = make_material(Palette.STONE)
		hoop.position.y = 0.28 + float(i) * 0.34
		body.add_child(hoop)

	add_snow_cap(body, 0.3, 0.3, 0.95)
