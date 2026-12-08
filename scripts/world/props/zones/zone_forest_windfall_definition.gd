extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ЛЕС: БУРЕЛОМ (уникальный объект, без коллизии).
## 2–3 наклонённых ствола из общего комля — читается как завал на маршруте.
## Материал: WOOD_DARK (1).
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var bark: StandardMaterial3D = make_material(pick_color(Palette.WOOD_DARK))
	var trunks: int = rng.randi_range(2, 3)

	# Комель.
	ZoneKit.cylinder(self, "Root", 0.5, 0.6, 0.4, 7, Vector3(0.0, 0.2, 0.0), bark)

	for i in trunks:
		var length: float = rng.randf_range(4.0, 6.0)
		var angle: float = rng.randf_range(0.0, 360.0)
		var lean: float = rng.randf_range(28.0, 55.0)
		var trunk := ZoneKit.cylinder(self, "Trunk%d" % i, 0.12, 0.26, length, 6,
			Vector3(0.0, 0.3, 0.0), bark)
		# Наклон задаётся поворотом вокруг горизонтальной оси + разворот по курсу.
		trunk.rotation_degrees = Vector3(lean, angle, 0.0)
		# Смещаем центр так, чтобы комель остался у корня.
		trunk.position += Vector3(
			sin(deg_to_rad(angle)) * length * 0.5 * cos(deg_to_rad(lean)),
			cos(deg_to_rad(lean)) * length * 0.5,
			cos(deg_to_rad(angle)) * length * 0.5 * cos(deg_to_rad(lean))
		)
