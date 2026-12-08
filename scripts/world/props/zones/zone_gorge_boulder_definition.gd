extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## УЩЕЛЬЕ: ВАЛУН (массовый тип, MultiMesh).
## Крупная глыба 2–4 м со сколами (джиттер вершин), снежная шапка.
## Материалы: STONE + SNOW. Коллизии нет — стены зоны дают скалы-кластеры.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var size: float = rng.randf_range(2.0, 4.0)
	var rock := ZoneKit.blob(self, "Boulder", size * 0.5, size * 0.8, 6, 3,
		Vector3(0.0, size * 0.3, 0.0), stone)
	rock.scale = Vector3(
		rng.randf_range(0.9, 1.3),
		rng.randf_range(0.75, 1.0),
		rng.randf_range(0.9, 1.3)
	)
	jitter_primitive(rock, size * 0.06)
	rock.rotation_degrees.y = rng.randf_range(0.0, 360.0)

	ZoneKit.blob(self, "SnowCap", size * 0.4, size * 0.16, 6, 3,
		Vector3(0.0, size * 0.72, 0.0), snow)
