extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## БОЛОТО: ЛУЖА (массовый тип, MultiMesh, visual only).
## Плоский тёмный диск 1.2–3.2 м радиусом; без коллизии и без прозрачности
## (план: без transparent-материалов, лужи ≤5% площади зоны).
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var water: StandardMaterial3D = make_material(Palette.WATER, Color.BLACK, 0.0)
	water.roughness = 0.18
	water.metallic = 0.15

	var radius: float = rng.randf_range(1.2, 3.2)
	var mi := ZoneKit.cylinder(self, "Water", radius, radius * 0.97, 0.04, 9,
		Vector3(0.0, 0.02, 0.0), water)
	mi.scale = Vector3(1.0, 1.0, rng.randf_range(0.7, 1.0))
	mi.rotation_degrees.y = rng.randf_range(0.0, 360.0)
