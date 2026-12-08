extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ПОЛЯ: СИЛУЭТНЫЙ ЗАБОР (уникальный объект, без коллизии).
## 3–5 столбов + 2 жерди; на дальней дистанции читается как линия горизонта.
## Материал: WOOD_DARK (1) — самая дешёвая склейка.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var wood: StandardMaterial3D = make_material(pick_color(Palette.WOOD_DARK))

	var posts: int = rng.randi_range(3, 5)
	var step: float = rng.randf_range(1.8, 2.4)
	var length: float = float(posts - 1) * step
	var post_h: float = rng.randf_range(1.0, 1.3)

	for i in posts:
		var x: float = -length * 0.5 + float(i) * step
		var mi := ZoneKit.box(self, "Post%d" % i, Vector3(0.12, post_h, 0.12),
			Vector3(x, post_h * 0.5, 0.0), wood)
		mi.rotation_degrees = Vector3(0.0, 0.0, rng.randf_range(-4.0, 4.0))

	for rail in 2:
		ZoneKit.box(self, "Rail%d" % rail, Vector3(length + 0.2, 0.07, 0.05),
			Vector3(0.0, post_h * (0.55 + 0.25 * float(rail)), 0.0), wood)
