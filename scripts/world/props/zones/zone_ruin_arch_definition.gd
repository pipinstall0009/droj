extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## РУИНЫ: АРКА / ПРОЁМ (уникальный объект с коллизией).
## Две опоры + перекладина; часть арок обрушена (перекладина висит одним краем).
## Материалы: STONE + SNOW. Коллизия — один StaticBody с двумя коробками опор.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")

const SPAN: float = 3.2


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var height: float = rng.randf_range(3.2, 4.6)
	var pillar := Vector3(0.55, height, 0.6)

	for side in [-1.0, 1.0]:
		ZoneKit.box(self, "Pillar%d" % int(side), pillar,
			Vector3(side * SPAN * 0.5, height * 0.5, 0.0), stone)
		ZoneKit.blob(self, "Snow%d" % int(side), 0.36, 0.16, 7, 3,
			Vector3(side * SPAN * 0.5, height + 0.06, 0.0), snow)

	var broken: bool = rng.randf() < 0.4
	var lintel_h: float = rng.randf_range(0.45, 0.6)
	var lintel := Vector3(SPAN + 0.9, lintel_h, 0.7)
	var lintel_mi := ZoneKit.box(self, "Lintel", lintel,
		Vector3(0.0, height + lintel_h * 0.5, 0.0), stone)
	if broken:
		# Обрушенный край: перекладина наклонена и короче опоры.
		lintel_mi.rotation_degrees.z = rng.randf_range(9.0, 16.0)
		lintel_mi.position.x = -rng.randf_range(0.3, 0.6)
	else:
		ZoneKit.blob(self, "SnowLintel", SPAN * 0.42, 0.14, 7, 3,
			Vector3(0.0, height + lintel_h + 0.06, 0.0), snow)

	# Коллизия: опоры — по коробке на каждую (план: арки входят в 10–15 тел зоны).
	for side in [-1.0, 1.0]:
		ZoneKit.box_body(self, pillar,
			Vector3(side * SPAN * 0.5, height * 0.5, 0.0), "Body%d" % int(side))

	add_snow_drifts(self, 1.6)
