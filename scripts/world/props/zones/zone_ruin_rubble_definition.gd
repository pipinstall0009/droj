extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## РУИНЫ: ОБЛОМКИ (массовый тип, MultiMesh).
## Кучка битого камня: 3–6 плит под случайными углами, без коллизии
## (план: мелкие обломки — visual only, отдельный StaticBody на камень запрещён).
## Материалы: STONE + SNOW.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var pieces: int = rng.randi_range(3, 6)
	for i in pieces:
		var size := Vector3(
			rng.randf_range(0.3, 1.1),
			rng.randf_range(0.12, 0.35),
			rng.randf_range(0.3, 1.0)
		)
		var pos := Vector3(
			rng.randf_range(-0.8, 0.8),
			size.y * 0.5 + rng.randf_range(-0.02, 0.06),
			rng.randf_range(-0.8, 0.8)
		)
		var mi := ZoneKit.box(self, "Slab%d" % i, size, pos, stone)
		mi.rotation_degrees = Vector3(
			rng.randf_range(-12.0, 12.0),
			rng.randf_range(0.0, 180.0),
			rng.randf_range(-12.0, 12.0)
		)

	# Снег лежит на обломках: пара плоских «пятен» сверху.
	for i in 2:
		ZoneKit.box(self, "SnowPatch%d" % i,
			Vector3(rng.randf_range(0.5, 0.9), 0.05, rng.randf_range(0.4, 0.8)),
			Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.2, 0.4),
				rng.randf_range(-0.5, 0.5)), snow)
