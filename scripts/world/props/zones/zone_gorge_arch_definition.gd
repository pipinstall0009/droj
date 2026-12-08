extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## УЩЕЛЬЕ: КАМЕННАЯ АРКА — ориентир S5 (h ≈ 10 м).
## Две опоры из блоков + клинчатый свод из 6 блоков; снег лежит на своде.
## Материалы: STONE + SNOW. Коллизия: два тела по опорам (план: 2 box).
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")

const SPAN := 6.0


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var height: float = rng.randf_range(8.0, 10.0)
	var pillar_w: float = 1.4

	for side in [-1.0, 1.0]:
		# Опоры из трёх блоков — «сложенная» кладка без щелей.
		for i in 3:
			var h: float = height / 3.0
			var w: float = pillar_w * (1.0 + 0.06 * float(2 - i))
			ZoneKit.box(self, "Pillar%d_%d" % [int(side), i], Vector3(w, h * 1.02, w * 0.9),
				Vector3(side * SPAN * 0.5, h * 0.5 + float(i) * h, 0.0), stone)
		ZoneKit.box_body(self, Vector3(pillar_w, height, pillar_w * 0.9),
			Vector3(side * SPAN * 0.5, height * 0.5, 0.0), "Body%d" % int(side))

	# Свод: блоки по дуге между опорами.
	var blocks: int = 6
	for i in blocks:
		var t: float = float(i) / float(blocks - 1)
		var x: float = lerpf(-SPAN * 0.5, SPAN * 0.5, t)
		var arc: float = sin(t * PI) * 1.1
		var mi := ZoneKit.box(self, "Voussoir%d" % i, Vector3(1.15, 0.55, 1.1),
			Vector3(x, height + 0.2 + arc, 0.0), stone)
		mi.rotation_degrees.z = (t - 0.5) * 34.0

	ZoneKit.box(self, "SnowLedge", Vector3(SPAN * 0.7, 0.09, 0.9),
		Vector3(0.0, height + 1.35, 0.0), snow)
