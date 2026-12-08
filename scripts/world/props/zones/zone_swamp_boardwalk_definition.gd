extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## БОЛОТО: МОСТКИ (уникальный объект с коллизией).
## 5–8 досок на двух лагах, снежная полоса поверх; маршрут через лужи
## собирается тем, что стример ставит мостки вдоль чанка.
## Материалы: WOOD_DARK + SNOW. Коллизия: одна коробка по настилу.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var wood: StandardMaterial3D = make_material(pick_color(Palette.WOOD_DARK))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var planks: int = rng.randi_range(5, 8)
	var plank_w: float = rng.randf_range(1.0, 1.3)
	var step: float = 0.42
	var length: float = float(planks) * step
	var top_y: float = 0.28

	# Лаги.
	for side in [-1.0, 1.0]:
		ZoneKit.box(self, "Beam%d" % int(side),
			Vector3(0.12, 0.12, length + 0.2),
			Vector3(side * plank_w * 0.36, top_y - 0.09, 0.0), wood)

	# Доски поперёк движения (ось Z) — настил вдоль локального Z.
	for i in planks:
		var z: float = -length * 0.5 + step * 0.5 + float(i) * step
		var mi := ZoneKit.box(self, "Plank%d" % i,
			Vector3(plank_w, 0.07, step * 0.82),
			Vector3(rng.randf_range(-0.03, 0.03), top_y, z), wood)
		mi.rotation_degrees.y = rng.randf_range(-1.5, 1.5)

	ZoneKit.box(self, "SnowStripe", Vector3(plank_w * 0.7, 0.03, length * 0.9),
		Vector3(0.0, top_y + 0.05, 0.0), snow)

	ZoneKit.box_body(self, Vector3(plank_w, 0.2, length), Vector3(0.0, top_y, 0.0))
