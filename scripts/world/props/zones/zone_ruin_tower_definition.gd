extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## РУИНЫ: БАШНЯ — главный ориентир и occluder зоны S2 (h 15–18 м).
## Три степени разрушения по сиду: 0 — целая с зубцами, 1 — снесена вершина,
## 2 — разлом на две трети. Геометрия снизу сплошная, без щелей.
## Материалы: STONE + SNOW + холодное окно (3) — в бюджете плана 6–8 DC.
## Коллизия: одно тело-коробка по основанию (план: 1 box (основание)).
## ============================================================================

const ZoneKit := preload("res://scripts/world/props/zones/zone_kit_framework.gd")


func build() -> void:
	var stone: StandardMaterial3D = make_material(pick_color(Palette.STONE))
	var snow: StandardMaterial3D = make_material(Palette.SNOW)

	var height: float = rng.randf_range(15.0, 18.0)
	var damage: int = rng.randi_range(0, 2)
	var base: float = rng.randf_range(3.6, 4.4)
	var segments: int = 7
	var visible_segments: int = segments if damage == 0 else (segments - 2 if damage == 1 else segments - 4)
	var seg_h: float = height / float(segments)

	# Основание шире и сплошное — башня работает окклюдером.
	ZoneKit.box(self, "Base", Vector3(base, seg_h * 1.6, base),
		Vector3(0.0, seg_h * 0.8, 0.0), stone)
	ZoneKit.box_body(self, Vector3(base, seg_h * 1.6, base),
		Vector3(0.0, seg_h * 0.8, 0.0))

	for i in visible_segments:
		var t: float = float(i) / float(segments)
		var w: float = base * (1.0 - 0.35 * t)
		var mi := ZoneKit.box(self, "Tier%d" % i, Vector3(w, seg_h * 1.02, w),
			Vector3(rng.randf_range(-0.06, 0.06), seg_h * 1.6 + seg_h * 0.5 + float(i) * seg_h,
				rng.randf_range(-0.06, 0.06)), stone)
		# Слегка «пьяная» кладка: каждый ярус повёрнут на пару градусов.
		mi.rotation_degrees.y = rng.randf_range(-4.0, 4.0)

	var top_y: float = seg_h * 1.6 + float(visible_segments) * seg_h

	# Холодное окно-эмиссия: единственный световой акцент башни, без OmniLight.
	var window := MeshInstance3D.new()
	window.name = "Window"
	var win_mesh := BoxMesh.new()
	win_mesh.size = Vector3(0.34, 0.9, 0.08)
	window.mesh = win_mesh
	window.material_override = make_material(Palette.SNOW_SHADOW.darkened(0.35),
		Color(0.55, 0.72, 1.0), 1.8)
	window.position = Vector3(0.0, top_y - seg_h * 2.2, -base * 0.28)
	self.add_child(window)

	if damage == 0:
		# Зубцы: 4 коротких блока по периметру вершины.
		var w_top: float = base * 0.65
		for i in 4:
			var angle: float = TAU * float(i) / 4.0
			ZoneKit.box(self, "Merlon%d" % i, Vector3(0.5, 0.8, 0.5),
				Vector3(cos(angle) * w_top * 0.5, top_y + 0.4, sin(angle) * w_top * 0.5), stone)
		ZoneKit.blob(self, "SnowTop", base * 0.42, 0.3, 7, 3,
			Vector3(0.0, top_y + 0.1, 0.0), snow)
	elif damage == 1:
		ZoneKit.box(self, "BrokenTop", Vector3(base * 0.5, 0.5, base * 0.4),
			Vector3(0.3, top_y + 0.2, -0.2), stone)

	# Основание обнимает снег.
	add_snow_drifts(self, base * 0.85)
