extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## БОЛОТО: КОРЯГА / СУХОЕ ДЕРЕВО (массовый тип, MultiMesh).
## Кривой ствол из 2–3 сегментов с изломом + 1–2 сука, без кроны.
## Материалы: WOOD_DARK (+ SNOW на сломе).
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var wood: StandardMaterial3D = make_material(pick_color(Palette.WOOD_DARK))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var height: float = rng.randf_range(2.6, 5.6)
	var segments: int = rng.randi_range(2, 3)
	var seg_h: float = height / float(segments)
	var pos := Vector3.ZERO

	for i in segments:
		var r: float = lerpf(0.26, 0.14, float(i) / float(segments))
		var mi := ZoneKit.cylinder(self, "Trunk%d" % i, r * 0.85, r, seg_h,
			6, pos + Vector3(0.0, seg_h * 0.5, 0.0), wood)
		mi.rotation_degrees = Vector3(rng.randf_range(-8.0, 8.0),
			rng.randf_range(0.0, 180.0), rng.randf_range(-8.0, 8.0))
		pos += Vector3(rng.randf_range(-0.18, 0.18), seg_h, rng.randf_range(-0.18, 0.18))

	for i in rng.randi_range(1, 2):
		var branch := ZoneKit.cylinder(self, "Branch%d" % i, 0.05, 0.11,
			rng.randf_range(0.8, 1.6), 5,
			pos + Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.4, 0.1), 0.0), wood)
		branch.rotation_degrees = Vector3(rng.randf_range(35.0, 65.0),
			rng.randf_range(0.0, 360.0), 0.0)

	ZoneKit.blob(self, "SnowTip", 0.2, 0.08, 6, 3,
		pos + Vector3(0.0, 0.06, 0.0), snow)
