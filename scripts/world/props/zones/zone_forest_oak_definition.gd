extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ЛЕС: СТАРЫЙ ДУБ (массовый тип, 3 варианта).
## Толстый ствол 12–14 м, редкая «раскидистая» крона из 3–5 крупных блобов —
## силуэт намеренно отличается от ели (TreeGenerator): ель конус, дуб зонт.
## Материалы: WOOD_DARK + PINE + SNOW — три; склейка даёт 2–3 draw call.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")

## Ориентир-дуб ставится один раз и получает коллизию (план: 1 capsule);
## массовые дубы в лесу — без коллизии (MultiMesh не умеет per-instance).
var collision: bool = false


func build() -> void:
	var bark: StandardMaterial3D = make_material(pick_color(Palette.WOOD_DARK))
	var leaves: StandardMaterial3D = make_material(pick_color(Palette.PINE).lightened(0.08))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var height: float = rng.randf_range(12.0, 14.0)
	var trunk_r: float = rng.randf_range(0.34, 0.46)

	ZoneKit.cylinder(self, "Trunk", trunk_r * 0.72, trunk_r * 1.25, height * 0.62,
		7, Vector3(0.0, height * 0.31, 0.0), bark)

	# 3–4 ветви-скелета, от них — крона.
	var crown_y: float = height * 0.62
	for i in rng.randi_range(3, 4):
		var angle: float = TAU * float(i) / 4.0 + rng.randf_range(-0.4, 0.4)
		var reach: float = rng.randf_range(1.2, 2.1)
		var branch := ZoneKit.cylinder(self, "Branch%d" % i, 0.09, 0.2,
			reach, 5,
			Vector3(cos(angle) * reach * 0.4, crown_y + rng.randf_range(0.0, 1.2),
				sin(angle) * reach * 0.4), bark)
		branch.rotation_degrees = Vector3(
			sin(angle) * rng.randf_range(35.0, 50.0),
			angle * 57.3,
			-cos(angle) * rng.randf_range(35.0, 50.0)
		)

	# Крона-зонтик: крупные плоские блобы, между ними видны ветви.
	var blobs: int = rng.randi_range(3, 5)
	for i in blobs:
		var angle: float = TAU * float(i) / float(blobs) + rng.randf_range(-0.3, 0.3)
		var dist: float = rng.randf_range(0.6, 1.9)
		var r: float = rng.randf_range(1.5, 2.4)
		ZoneKit.blob(self, "Crown%d" % i, r, r * 0.62, 7, 4,
			Vector3(cos(angle) * dist, height - rng.randf_range(0.4, 1.6),
				sin(angle) * dist), leaves)

	ZoneKit.blob(self, "SnowCrown", rng.randf_range(1.2, 1.8), 0.35, 7, 3,
		Vector3(0.0, height - 0.15, 0.0), snow)
	add_snow_drifts(self, 1.4)

	if collision:
		ZoneKit.capsule_body(self, trunk_r * 1.4, height * 0.62,
			Vector3(0.0, height * 0.31, 0.0))
