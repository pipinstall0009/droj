extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ЛЕС: ПОВАЛЕННЫЙ СТВОЛ (уникальный объект с коллизией).
## Лежит вдоль локального Z, 4–7 м; снежная полоса сверху.
## Материалы: WOOD_DARK + SNOW. Коллизия: одна коробка по стволу.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var bark: StandardMaterial3D = make_material(pick_color(Palette.WOOD_DARK))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var length: float = rng.randf_range(4.0, 7.0)
	var radius: float = rng.randf_range(0.3, 0.45)

	var trunk := ZoneKit.cylinder(self, "Log", radius * 0.8, radius, length, 7,
		Vector3(0.0, radius, 0.0), bark)
	trunk.rotation_degrees.x = 90.0
	# Пень с одного торца.
	ZoneKit.cylinder(self, "Stump", radius * 1.1, radius * 1.2, 0.5, 7,
		Vector3(0.0, 0.25, -length * 0.5), bark)

	ZoneKit.box(self, "SnowStripe", Vector3(radius * 1.4, 0.05, length * 0.86),
		Vector3(0.0, radius * 1.7, 0.0), snow)

	ZoneKit.box_body(self, Vector3(radius * 2.0, radius * 1.9, length),
		Vector3(0.0, radius, 0.0))
