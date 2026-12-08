extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ПОЛЯ: МАЧТА-МАЯК — единственный источник света зоны S4 (h 14–16 м).
## Решётчатая мачта с раскосами, эмиссивная плашка наверху + один OmniLight3D
## БЕЗ теней (план: 0–1 свет на зону). Видна с большого расстояния.
## Материалы: STONE (металл) + WARM_LIGHT (2). Коллизия: одна капсула.
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")

const LIGHT_RANGE := 16.0


func build() -> void:
	var metal: StandardMaterial3D = make_material(Palette.STONE)
	metal.roughness = 0.45
	metal.metallic = 0.6
	var glow: StandardMaterial3D = make_material(Palette.WARM_LIGHT,
		Palette.WARM_LIGHT, 3.0)

	var height: float = rng.randf_range(14.0, 16.0)
	var base: float = rng.randf_range(0.9, 1.2)

	# Четыре ноги, сходящиеся кверху.
	for i in 4:
		var angle: float = TAU * float(i) / 4.0 + PI * 0.25
		var leg := ZoneKit.box(self, "Leg%d" % i, Vector3(0.14, height, 0.14),
			Vector3(cos(angle) * base * 0.5, height * 0.5, sin(angle) * base * 0.5), metal)
		leg.rotation_degrees = Vector3(
			sin(angle) * rng.randf_range(3.0, 4.5),
			angle * 57.3,
			-cos(angle) * rng.randf_range(3.0, 4.5)
		)

	# Раскосы: три пояса стяжек.
	for level in 3:
		var y: float = height * (0.35 + 0.2 * float(level))
		var s: float = base * (0.55 - 0.12 * float(level))
		for i in 2:
			var ring := ZoneKit.box(self, "Brace%d_%d" % [level, i],
				Vector3(s, 0.09, 0.09), Vector3(0.0, y, 0.0), metal)
			ring.rotation_degrees.y = float(i) * 90.0

	# Плашка-маяк сверху: светится из любого конца зоны.
	ZoneKit.box(self, "Lamp", Vector3(0.7, 0.5, 0.7), Vector3(0.0, height + 0.25, 0.0), glow)
	ZoneKit.cylinder(self, "Cap", 0.0, 0.5, 0.5, 4, Vector3(0.0, height + 0.7, 0.0), metal)

	var light := OmniLight3D.new()
	light.name = "BeaconLight"
	light.light_color = Palette.WARM_LIGHT
	light.light_energy = 1.4
	light.omni_range = LIGHT_RANGE
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 120.0
	light.distance_fade_length = 30.0
	light.position = Vector3(0.0, height + 0.3, 0.0)
	add_child(light)

	# Коллизия мачты: одна коробка по основанию.
	ZoneKit.box_body(self, Vector3(base, height, base), Vector3(0.0, height * 0.5, 0.0))
