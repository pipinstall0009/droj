extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## БОЛОТО: АЛТАРЬ-ОРИЕНТИР S3 (10 м, узел «дерево + камни»).
## По решению ревью — БЕЗ OmniLight: ориентир читается силуэтом и слабой
## эмиссией руны (не светит на снег, DC не растёт от света).
## Материалы: STONE + WOOD_DARK + эмиссивная руна (3).
## Коллизия: одно тело-коробка по плите.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var wood: StandardMaterial3D = make_material(pick_color(Palette.WOOD_DARK))
	var rune: StandardMaterial3D = make_material(Palette.SNOW_SHADOW.darkened(0.4),
		Color(0.5, 0.75, 0.55), 1.2)

	# Плита-постамент и жертвенный камень.
	ZoneKit.box(self, "Plinth", Vector3(2.2, 0.35, 2.2), Vector3(0.0, 0.17, 0.0), stone)
	ZoneKit.box(self, "Altar", Vector3(1.2, 0.8, 0.9), Vector3(0.0, 0.75, 0.0), stone)
	ZoneKit.box(self, "Rune", Vector3(0.5, 0.04, 0.5), Vector3(0.0, 1.17, 0.0), rune)
	ZoneKit.box_body(self, Vector3(2.2, 1.2, 2.2), Vector3(0.0, 0.6, 0.0))

	# Мёртвое дерево за алтарём: 10 м, искривлённый ствол и три сука.
	var trunk_h: float = 10.0
	var pos := Vector3(0.0, 0.0, 1.6)
	var segments: int = 3
	var seg_h: float = trunk_h / float(segments)
	for i in segments:
		var r: float = lerpf(0.45, 0.22, float(i) / float(segments))
		var mi := ZoneKit.cylinder(self, "Trunk%d" % i, r * 0.85, r, seg_h,
			7, pos + Vector3(0.0, seg_h * 0.5, 0.0), wood)
		mi.rotation_degrees = Vector3(rng.randf_range(-6.0, 6.0),
			rng.randf_range(0.0, 180.0), rng.randf_range(-6.0, 6.0))
		pos += Vector3(rng.randf_range(-0.25, 0.25), seg_h, rng.randf_range(-0.2, 0.2))

	for i in 3:
		var branch := ZoneKit.cylinder(self, "Branch%d" % i, 0.06, 0.13,
			rng.randf_range(1.2, 2.2), 5,
			Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(5.5, 8.5), 1.6), wood)
		branch.rotation_degrees = Vector3(rng.randf_range(40.0, 70.0),
			rng.randf_range(0.0, 360.0), 0.0)
