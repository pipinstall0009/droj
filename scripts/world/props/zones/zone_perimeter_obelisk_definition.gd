extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ПЕРИМЕТР: ОБЕЛИСК (18–20 м, силуэт на горизонте).
## Без коллизии и без света — только контур и короткий эмиссивный штрих.
## Материалы: STONE + эмиссия (2).
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var glow: StandardMaterial3D = make_material(Palette.SNOW_SHADOW,
		Color(0.6, 0.78, 1.0), 1.6)

	var height: float = rng.randf_range(18.0, 20.0)
	var base: float = rng.randf_range(1.6, 2.0)

	# Сужающийся столб из трёх сегментов.
	for i in 3:
		var h: float = height / 3.0
		var w: float = base * (1.0 - 0.22 * float(i))
		ZoneKit.box(self, "Segment%d" % i, Vector3(w, h, w),
			Vector3(0.0, h * 0.5 + float(i) * h, 0.0), stone)
	ZoneKit.box(self, "Pyramid", Vector3(base * 0.5, 0.5, base * 0.5),
		Vector3(0.0, height + 0.25, 0.0), stone)

	# Эмиссивный штрих — читается с ядра как метка периметра.
	ZoneKit.box(self, "Sigil", Vector3(0.24, 1.4, 0.06),
		Vector3(0.0, height * 0.72, -base * 0.38), glow)
