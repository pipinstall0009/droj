extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## БОЛОТО: КАМЫШ (массовый тип, MultiMesh).
## Пучок тонких стеблей 0.5–1.4 м, наклон в стороны, 2–3 оттенка сухого тростника.
## Материалы: один REED (склейка → 1 draw call на вариант).
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var reed: StandardMaterial3D = make_material(pick_color(Palette.REED))
	var stalks: int = rng.randi_range(6, 11)

	for i in stalks:
		var h: float = rng.randf_range(0.5, 1.4)
		var mi := ZoneKit.box(self, "Stalk%d" % i,
			Vector3(0.035, h, 0.035),
			Vector3(rng.randf_range(-0.35, 0.35), h * 0.5,
				rng.randf_range(-0.35, 0.35)), reed)
		mi.rotation_degrees = Vector3(
			rng.randf_range(-14.0, 14.0),
			rng.randf_range(0.0, 180.0),
			rng.randf_range(-14.0, 14.0)
		)
