extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ПОЛЯ: ТРАВА (массовый тип, MultiMesh).
## Пучок сухих стеблей 0.35–0.8 м, без коллизии. Материал один — REED.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var reed: StandardMaterial3D = make_material(pick_color(Palette.REED))
	var stalks: int = rng.randi_range(4, 8)

	for i in stalks:
		var h: float = rng.randf_range(0.35, 0.8)
		var mi := ZoneKit.box(self, "Blade%d" % i,
			Vector3(0.045, h, 0.02),
			Vector3(rng.randf_range(-0.28, 0.28), h * 0.5,
				rng.randf_range(-0.28, 0.28)), reed)
		mi.rotation_degrees = Vector3(rng.randf_range(-18.0, 18.0),
			rng.randf_range(0.0, 180.0), rng.randf_range(-18.0, 18.0))
