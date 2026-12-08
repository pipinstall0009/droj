extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## РУИНЫ: КОЛОННА (массовый тип, MultiMesh).
## Набор высот 2.5–7 м, 2–4 сегмента со сколом, снежная шапка у целых.
## Материалы: STONE + SNOW — ровно два, чтобы склейка дала 2 draw call.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var height: float = rng.randf_range(2.5, 7.0)
	var segments: int = rng.randi_range(2, 4)
	var broken: bool = rng.randf() < 0.45
	var segment_h: float = height / float(segments)
	var y: float = 0.0
	var radius: float = rng.randf_range(0.28, 0.42)

	for i in segments:
		# Каждый следующий сегмент тоньше и повёрнут — «разрушенное» без щелей.
		var r: float = radius * (1.0 - 0.12 * float(i))
		var mi := ZoneKit.cylinder(self, "Segment%d" % i, r * 0.92, r, segment_h * 0.98,
			6, Vector3(rng.randf_range(-0.05, 0.05), y + segment_h * 0.5,
				rng.randf_range(-0.05, 0.05)), stone)
		mi.rotation_degrees.y = rng.randf_range(-18.0, 18.0)
		y += segment_h

	if not broken:
		var top_r: float = radius * rng.randf_range(0.8, 1.0)
		ZoneKit.cylinder(self, "Cap", top_r, top_r * 1.05, 0.16, 6,
			Vector3(0.0, y + 0.08, 0.0), stone)
		ZoneKit.blob(self, "SnowCap", top_r * 1.1, top_r * 0.5, 7, 3,
			Vector3(0.0, y + 0.2, 0.0), snow)
	else:
		# Скол: косой «зуб» сверху, снега нет — колонна обломана.
		ZoneKit.box(self, "Break", Vector3(radius * 1.4, 0.3, radius * 1.2),
			Vector3(rng.randf_range(-0.1, 0.1), y + 0.12, 0.0), stone)

	add_snow_drifts(self, radius * 2.2)
