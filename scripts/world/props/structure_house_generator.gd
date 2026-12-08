extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ДОМ — сруб с двускатной крышей, снежным слоем по коньку и тёплым окном.
## Джиттер вершин к домам НЕ применяется: нужна архитектурная чёткость.
## ============================================================================

const WALL_SIZE := Vector3(2.2, 1.5, 2.6)
const ROOF_SIZE := Vector3(2.7, 0.95, 3.0)

func build() -> void:
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -0.2          # утоплено в снег
	add_child(body)

	var walls := MeshInstance3D.new()
	walls.name = "Walls"
	var wb := BoxMesh.new()
	wb.size = WALL_SIZE
	walls.mesh = wb
	walls.material_override = make_material(pick_color(Palette.WOOD_LIGHT))
	walls.position.y = WALL_SIZE.y * 0.5
	body.add_child(walls)

	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	var prism := PrismMesh.new()
	prism.size = ROOF_SIZE
	roof.mesh = prism
	roof.material_override = make_material(pick_color(Palette.WOOD_DARK))
	roof.position.y = WALL_SIZE.y + ROOF_SIZE.y * 0.5
	body.add_child(roof)

	# Снежный слой на крыше: чуть шире и выше конька — снег «лежит» на скатах.
	var roof_snow := MeshInstance3D.new()
	roof_snow.name = "SnowRoof"
	var snow_prism := PrismMesh.new()
	snow_prism.size = Vector3(ROOF_SIZE.x + 0.25, 0.22, ROOF_SIZE.z + 0.25)
	roof_snow.mesh = snow_prism
	roof_snow.material_override = make_material(Palette.SNOW)
	roof_snow.position.y = WALL_SIZE.y + ROOF_SIZE.y + 0.09
	body.add_child(roof_snow)

	# Тёплое окно: единственный тёплый акцент дома (emission ~2.0).
	var window := MeshInstance3D.new()
	window.name = "Window"
	var win_box := BoxMesh.new()
	win_box.size = Vector3(0.34, 0.4, 0.06)
	window.mesh = win_box
	window.material_override = make_material(
		pick_color(Palette.WOOD_DARK), Palette.WARM_LIGHT, 2.0
	)
	window.position = Vector3(-0.55, 0.95, -WALL_SIZE.z * 0.5 - 0.03)
	body.add_child(window)

	add_snow_drifts(self, 1.7)
