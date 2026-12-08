extends "res://scripts/world/props/structure_prop_generator.gd"
## ============================================================================
## ЕЛЬ В СНЕГУ — v2, скульптурная.
##
## Что изменилось против v1 (шары-ярусы):
##   • ярус = конусная юбка со свесом и рваным краем, а не SphereMesh;
##   • между ярусами просветы, ствол читается сквозь них;
##   • выступающие кончики ветвей — детализация СИЛУЭТА, а не поверхности;
##   • снег — мантия на верхней части каждого склона, толще с наветренной
##     стороны, а не отдельная «шапка-блин» сверху;
##   • корневой наплыв и лапы корней у комля;
##   • вершинное AO: низ темнее, изнанка юбки холоднее и темнее — глубина
##     без SSAO и без дополнительных источников света;
##   • верхушка-лидер над последним ярусом.
##
## Бюджет: ОДИН материал на все ели проекта (вершинные цвета), поэтому
## MeshMerger.merge_parts() даёт 1 поверхность → 1 draw call на вариант
## вместо 3 (WOOD_DARK / PINE / SNOW). Треугольники: LOD0 ≈ 285, LOD1 ≈ 85,
## LOD2 ≈ 22. Дальние LOD сохраняют габарит — ель не «прыгает» при смене.
##
## Контракт стримера (level_chunk_streamer.gd):
##   setup(seed) → build(); _collect_parts() читает ТОЛЬКО material_override,
##   поэтому он выставлен на каждом MeshInstance3D. Имена узлов явные —
##   без них Godot нумерует узлы глобальным счётчиком и дерево перестаёт
##   быть детерминированным.
##
## Детерминизм: весь шум из rng базового класса. Глобальные randf()/randi()
## не используются. make_variant() сохраняет и восстанавливает seed и state.
## ============================================================================

const VARIANT_COUNT: int = 3
const LOD_COUNT: int = 3

## Ярусы и грани по уровням детализации. Габарит сохраняется в _apply_lod().
const LOD_TIERS: Array[int] = [6, 4, 2]
const LOD_SKIRT_SIDES: Array[int] = [8, 6, 5]
const LOD_TRUNK_SIDES: Array[int] = [8, 6, 4]

## Вершинное затенение: низ ствола и изнанка юбки.
const AO_FLOOR: float = 0.52
const UNDER_SHADE: float = 0.42
const UNDER_COLD_MIX: float = 0.18

## Геометрия кроны.
const CROWN_SPAN: float = 2.6          # высота кроны = base_radius * CROWN_SPAN
const TIER_TAPER: float = 0.62         # насколько верхний ярус уже нижнего
const TIER_OVERLAP: float = 1.45       # перекрытие ярусов, чтобы не было щелей
const SNOW_LIFT: float = 0.035         # зазор мантии над склоном (нет z-fighting)
const TRUNK_SINK: float = 0.25         # погружение в снег, как в v1
const VARIANT_SEED_SALT: int = 7717

## Один материал и один набор вариантов на весь проект.
static var _surface_material: StandardMaterial3D = null
static var _variant_cache: Dictionary = {}

@export_group("Силуэт")
## -1 — архетип из сида; 0..2 — принудительно (густая / стройная / заметённая).
@export var tree_archetype: int = -1
@export var tree_height_scale: float = 1.0
@export var tree_lean_degrees: float = 4.0
@export var tree_branch_tips: bool = true

@export_group("Снег")
## 0 — бесснежная, 1 — тяжёлый мокрый снег (ярусы провисают сильнее).
@export var tree_snow_load: float = 0.6
## Перекос снежного покрова к наветренной стороне.
@export var tree_wind_bias: float = 0.35

@export_group("Рендер")
@export var tree_lod: int = 0
## Вернуть add_snow_cap()/add_snow_drifts() базы (даёт +1 поверхность).
@export var tree_legacy_snow: bool = false
## Коллизия только для одиночных деревьев-ориентиров; массовке она запрещена.
@export var tree_collision: bool = false

var _archetype: int = 0
var _tiers: int = 6
var _skirt_sides: int = 8
var _trunk_sides: int = 8
var _trunk_height: float = 1.8
var _trunk_radius: float = 0.17
var _base_radius: float = 0.85
var _crown_height: float = 2.2
var _crown_base: float = 1.1
var _tier_step: float = 0.37
var _tier_twist: float = 0.35
var _droop: float = 0.20
var _total_height: float = 3.5
var _crown_top: float = 3.3
var _snow_fraction: float = 0.5
var _wind_direction: float = 0.0
var _lod: int = 0
var _lean: Basis = Basis.IDENTITY
var _pine: Color = Color(0.10, 0.19, 0.16)
var _bark: Color = Color(0.30, 0.22, 0.15)
var _snow: Color = Color(0.87, 0.91, 0.98)
var _snow_shade: Color = Color(0.62, 0.68, 0.80)


# ============================================================ публичный API

## Совместимый путь: узлы как в v1 (Body / Trunk / Crown0..N), плюс Leader.
## Все части на одном материале — склейка даёт одну поверхность.
func build() -> void:
	_roll_params(tree_archetype)
	_apply_lod(tree_lod)

	var body := Node3D.new()
	body.name = "Body"
	body.position.y = -TRUNK_SINK
	add_child(body)

	var material: StandardMaterial3D = _material()

	var trunk_tool := SurfaceTool.new()
	trunk_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_trunk(trunk_tool)
	if _lod == 0:
		_emit_roots(trunk_tool)
	_emit_drift(trunk_tool)
	trunk_tool.set_material(material)
	var trunk := MeshInstance3D.new()
	trunk.name = "Trunk"
	trunk.mesh = trunk_tool.commit()
	trunk.material_override = material
	body.add_child(trunk)

	for tier in _tiers:
		var tier_tool := SurfaceTool.new()
		tier_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_emit_tier(tier_tool, tier)
		tier_tool.set_material(material)
		var crown := MeshInstance3D.new()
		crown.name = "Crown%d" % tier
		crown.mesh = tier_tool.commit()
		crown.material_override = material
		body.add_child(crown)

	var leader_tool := SurfaceTool.new()
	leader_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_leader(leader_tool)
	leader_tool.set_material(material)
	var leader := MeshInstance3D.new()
	leader.name = "Leader"
	leader.mesh = leader_tool.commit()
	leader.material_override = material
	body.add_child(leader)

	if tree_legacy_snow:
		add_snow_cap(body, _base_radius * 0.4, _base_radius * 0.4, _crown_top)
		add_snow_drifts(self, _base_radius * 1.1)
	if tree_collision:
		_add_collision(body)


## Один меш текущего дерева — для одиночной ели, превью или прямого MultiMesh.
func build_mesh() -> ArrayMesh:
	_roll_params(tree_archetype)
	return _compose(tree_lod)


## Детерминированный вариант для массовки и для GLB-бейкера.
## Кэшируется статически: 3 архетипа × 3 LOD, повторные вызовы бесплатны.
func make_variant(variant: int, lod: int = 0) -> ArrayMesh:
	var v: int = clampi(variant, 0, VARIANT_COUNT - 1)
	var l: int = clampi(lod, 0, LOD_COUNT - 1)
	var key: String = _cache_key(v, l)
	if _variant_cache.has(key):
		return _variant_cache[key]

	var saved_seed: int = rng.seed
	var saved_state: int = rng.state
	rng.seed = hash(Vector3i(v, l, VARIANT_SEED_SALT))
	# Вариант обязан отличаться от соседа: архетип задаём принудительно.
	_roll_params(v)
	var mesh: ArrayMesh = _compose(l)
	rng.seed = saved_seed
	rng.state = saved_state

	_variant_cache[key] = mesh
	return mesh


## Чтение прогретого кэша (стример после make_variant, тесты, отладка).
static func cached_variant(variant: int, lod: int = 0) -> ArrayMesh:
	for key in _variant_cache.keys():
		var parts: PackedStringArray = String(key).split("|")
		if parts.size() >= 2 and int(parts[0]) == variant and int(parts[1]) == lod:
			return _variant_cache[key]
	return null


static func clear_cache() -> void:
	_variant_cache.clear()
	_surface_material = null


# ============================================================ параметры

func _roll_params(archetype: int) -> void:
	_archetype = archetype if archetype >= 0 else rng.randi_range(0, VARIANT_COUNT - 1)
	match _archetype:
		1:
			# Стройная высокая: узкая, много ярусов, слабый свес.
			_tiers = rng.randi_range(6, 7)
			_base_radius = rng.randf_range(0.62, 0.76)
			_trunk_height = rng.randf_range(1.9, 2.4)
			_trunk_radius = rng.randf_range(0.13, 0.16)
			_droop = 0.15
		2:
			# Заметённая приземистая: широкая, снег давит ярусы вниз.
			_tiers = 4
			_base_radius = rng.randf_range(0.92, 1.08)
			_trunk_height = rng.randf_range(1.15, 1.45)
			_trunk_radius = rng.randf_range(0.18, 0.22)
			_droop = 0.27
		_:
			# Густая рабочая ель.
			_tiers = rng.randi_range(5, 6)
			_base_radius = rng.randf_range(0.78, 0.95)
			_trunk_height = rng.randf_range(1.5, 2.1)
			_trunk_radius = rng.randf_range(0.15, 0.19)
			_droop = 0.20

	_trunk_height *= tree_height_scale
	_trunk_radius *= tree_height_scale
	_base_radius *= tree_height_scale
	_crown_height = _base_radius * CROWN_SPAN
	_crown_base = _trunk_height * 0.58

	var load: float = clampf(tree_snow_load, 0.0, 1.0)
	_snow_fraction = load * 0.82
	if _archetype == 2:
		_snow_fraction = minf(_snow_fraction + 0.18, 0.92)
	# Мокрый снег тянет юбки вниз — силуэт реагирует на погоду.
	_droop *= 1.0 + load * 0.35

	_tier_twist = rng.randf_range(0.22, 0.52)
	_wind_direction = rng.randf() * TAU

	var lean_axis := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
	if lean_axis.length_squared() < 0.0001:
		lean_axis = Vector3.RIGHT
	var lean_angle: float = deg_to_rad(tree_lean_degrees) * rng.randf_range(0.35, 1.0)
	_lean = Basis(lean_axis.normalized(), lean_angle)

	_pine = pick_color(Palette.PINE)
	_bark = pick_color(Palette.WOOD_DARK)
	_snow = Palette.SNOW
	_snow_shade = Palette.SNOW_SHADOW


## LOD режет ярусы и грани, но сохраняет габарит: дальняя ель не «прыгает».
func _apply_lod(lod: int) -> void:
	_lod = clampi(lod, 0, LOD_COUNT - 1)
	_tiers = LOD_TIERS[_lod]
	_skirt_sides = LOD_SKIRT_SIDES[_lod]
	_trunk_sides = LOD_TRUNK_SIDES[_lod]
	_tier_step = _crown_height / float(_tiers)
	_crown_top = _crown_base + float(_tiers - 1) * _tier_step + _tier_step * TIER_OVERLAP
	_total_height = maxf(_crown_top + 0.3, 0.1)


func _compose(lod: int) -> ArrayMesh:
	_apply_lod(lod)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_trunk(tool)
	if _lod == 0:
		_emit_roots(tool)
	_emit_drift(tool)
	for tier in _tiers:
		_emit_tier(tool, tier)
	_emit_leader(tool)
	tool.set_material(_material())
	return tool.commit()


func _cache_key(variant: int, lod: int) -> String:
	return "%d|%d|%.3f|%.3f|%.2f|%d|%s|%s" % [
		variant, lod, tree_height_scale, tree_snow_load, tree_lean_degrees,
		tree_archetype, str(tree_branch_tips), str(tree_legacy_snow),
	]


# ============================================================ ствол и корни

func _emit_trunk(tool: SurfaceTool) -> void:
	var sway := Vector3(
		rng.randf_range(-0.06, 0.06) * tree_height_scale,
		0.0,
		rng.randf_range(-0.06, 0.06) * tree_height_scale
	)
	var base := Vector3(0.0, -0.12, 0.0)
	var flare := Vector3(0.0, _trunk_height * 0.16, 0.0)
	var top := Vector3(sway.x, _trunk_height, sway.z)
	_emit_frustum(tool, base, flare, _trunk_radius * 1.42, _trunk_radius,
		_trunk_sides, _bark, true, false)
	_emit_frustum(tool, flare, top, _trunk_radius, _trunk_radius * 0.42,
		_trunk_sides, _bark, false, true)


## Лапы корней: расходятся от комля и уходят под снег.
func _emit_roots(tool: SurfaceTool) -> void:
	var roots: int = rng.randi_range(3, 4)
	var phase: float = rng.randf() * TAU
	for i in roots:
		var angle: float = phase + TAU * float(i) / float(roots) + rng.randf_range(-0.2, 0.2)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var from_pos := Vector3(0.0, _trunk_height * 0.10, 0.0)
		var to_pos := direction * (_trunk_radius * 2.4) + Vector3(0.0, -0.10, 0.0)
		_emit_frustum(tool, from_pos, to_pos, _trunk_radius * 0.55, _trunk_radius * 0.18,
			4, _bark, false, true)


## Наст у подножия: входит в тот же меш, отдельного материала не требует.
func _emit_drift(tool: SurfaceTool) -> void:
	if _snow_fraction <= 0.02:
		return
	var sides: int = 6
	var radius: float = _base_radius * 1.05
	var tip := Vector3(0.0, 0.14 * tree_height_scale, 0.0)
	for s in sides:
		var a0: float = TAU * float(s) / float(sides)
		var a1: float = TAU * float(s + 1) / float(sides)
		var p0 := Vector3(cos(a0) * radius, -0.02, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, -0.02, sin(a1) * radius)
		_emit_tri(tool, tip, p0, p1, _snow, Vector3.UP)


# ============================================================ ярус кроны

func _emit_tier(tool: SurfaceTool, tier: int) -> void:
	var t: float = float(tier) / float(maxi(_tiers - 1, 1))
	var radius: float = _base_radius * (1.0 - TIER_TAPER * t)
	var y: float = _crown_base + float(tier) * _tier_step
	var height: float = _tier_step * TIER_OVERLAP
	var origin := Vector3(0.0, y, 0.0)
	var apex := Vector3(0.0, y + height, 0.0)

	var shade: float = lerpf(0.76, 1.08, t)
	var needle := Color(_pine.r * shade, _pine.g * shade, _pine.b * shade)
	var underside: Color = _pine.lerp(_snow_shade, UNDER_COLD_MIX) * UNDER_SHADE
	var snow_color: Color = _snow.lerp(_snow_shade, (1.0 - t) * 0.22)

	var ring: Array[Vector3] = []
	var radial_dirs: Array[Vector3] = []
	for s in _skirt_sides:
		var angle: float = TAU * float(s) / float(_skirt_sides) + _tier_twist * float(tier)
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var spread: float = rng.randf_range(0.80, 1.18)
		var sag: float = _droop * radius * rng.randf_range(0.55, 1.05)
		radial_dirs.append(radial)
		ring.append(origin + radial * radius * spread - Vector3(0.0, sag, 0.0))

	for s in _skirt_sides:
		var next: int = (s + 1) % _skirt_sides
		var outward: Vector3 = (radial_dirs[s] + radial_dirs[next]).normalized()
		_emit_tri(tool, apex, ring[s], ring[next], needle, outward)
		if _lod == 0:
			_emit_tri(tool, origin, ring[next], ring[s], underside, Vector3.DOWN)
		if _snow_fraction > 0.03 and _lod < 2:
			_emit_tier_snow(tool, apex, ring[s], ring[next],
				radial_dirs[s], radial_dirs[next], radius, height, snow_color)

	if _lod == 0 and tree_branch_tips and tier % 2 == 0:
		_emit_branch_tips(tool, apex, origin, ring, radial_dirs, radius, needle, snow_color)


## Мантия лежит на верхней части склона и толстеет с наветренной стороны.
func _emit_tier_snow(tool: SurfaceTool, apex: Vector3, a: Vector3, b: Vector3,
		dir_a: Vector3, dir_b: Vector3, radius: float, height: float,
		snow_color: Color) -> void:
	var middle: Vector3 = (dir_a + dir_b).normalized()
	var windward: float = 0.5 + 0.5 * cos(atan2(middle.z, middle.x) - _wind_direction)
	var bias: float = clampf(tree_wind_bias, 0.0, 1.0)
	var fraction: float = clampf(
		_snow_fraction * (1.0 - bias + bias * windward * 1.7), 0.08, 0.94)

	var normal_a: Vector3 = (dir_a * height + Vector3.UP * radius).normalized()
	var normal_b: Vector3 = (dir_b * height + Vector3.UP * radius).normalized()
	var snow_a: Vector3 = apex.lerp(a, fraction) + normal_a * SNOW_LIFT
	var snow_b: Vector3 = apex.lerp(b, fraction) + normal_b * SNOW_LIFT
	var snow_tip: Vector3 = apex + Vector3.UP * SNOW_LIFT
	_emit_tri(tool, snow_tip, snow_a, snow_b, snow_color, (normal_a + normal_b).normalized())


## Кончики ветвей выступают за юбку — детализация силуэта, а не поверхности.
func _emit_branch_tips(tool: SurfaceTool, apex: Vector3, origin: Vector3,
		ring: Array[Vector3], radial_dirs: Array[Vector3], radius: float,
		needle: Color, snow_color: Color) -> void:
	for tip_index in 2:
		var s: int = rng.randi_range(0, _skirt_sides - 1)
		var outward: Vector3 = radial_dirs[s]
		var anchor: Vector3 = apex.lerp(ring[s], 0.70)
		var tip_end: Vector3 = ring[s] + outward * radius * 0.30 - Vector3(0.0, radius * 0.12, 0.0)
		_emit_frustum(tool, anchor, tip_end, radius * 0.055, radius * 0.012,
			4, needle, false, false)
		var lateral: Vector3 = outward.cross(Vector3.UP)
		if lateral.length_squared() < 0.0001:
			lateral = Vector3.RIGHT
		lateral = lateral.normalized() * (radius * 0.055)
		var lift := Vector3.UP * 0.028
		_emit_quad(tool,
			anchor + lift - lateral, tip_end + lift - lateral,
			tip_end + lift + lateral, anchor + lift + lateral,
			snow_color, Vector3.UP)


## Верхушка-лидер над последним ярусом: ель не обрывается плоским конусом.
func _emit_leader(tool: SurfaceTool) -> void:
	var from_pos := Vector3(0.0, _crown_top - 0.06, 0.0)
	var to_pos := Vector3(0.0, _crown_top + 0.26 * tree_height_scale, 0.0)
	var sides: int = maxi(4, _skirt_sides - 3)
	_emit_frustum(tool, from_pos, to_pos, _base_radius * 0.09, 0.004,
		sides, _pine.lightened(0.05), false, false)
	if _snow_fraction > 0.03:
		var cap := Vector3(0.0, to_pos.y + 0.02, 0.0)
		var wide: float = _base_radius * 0.10
		for s in sides:
			var a0: float = TAU * float(s) / float(sides)
			var a1: float = TAU * float(s + 1) / float(sides)
			var p0 := from_pos + Vector3(cos(a0) * wide, 0.10, sin(a0) * wide)
			var p1 := from_pos + Vector3(cos(a1) * wide, 0.10, sin(a1) * wide)
			_emit_tri(tool, cap, p0, p1, _snow, Vector3.UP)


# ============================================================ примитивы

## Усечённый конус произвольной ориентации: ствол, корни, ветви, лидер.
func _emit_frustum(tool: SurfaceTool, from_pos: Vector3, to_pos: Vector3,
		radius_from: float, radius_to: float, sides: int, color: Color,
		cap_from: bool, cap_to: bool) -> void:
	var axis: Vector3 = to_pos - from_pos
	var length: float = axis.length()
	if length < 0.0001 or sides < 3:
		return
	var direction: Vector3 = axis / length
	var reference: Vector3 = Vector3.UP
	if absf(direction.dot(reference)) > 0.92:
		reference = Vector3.RIGHT
	var side_axis: Vector3 = direction.cross(reference).normalized()
	var up_axis: Vector3 = side_axis.cross(direction).normalized()

	var ring_from: Array[Vector3] = []
	var ring_to: Array[Vector3] = []
	var radials: Array[Vector3] = []
	for s in sides:
		var angle: float = TAU * float(s) / float(sides)
		var radial: Vector3 = side_axis * cos(angle) + up_axis * sin(angle)
		radials.append(radial)
		ring_from.append(from_pos + radial * radius_from)
		ring_to.append(to_pos + radial * radius_to)

	for s in sides:
		var next: int = (s + 1) % sides
		var outward: Vector3 = (radials[s] + radials[next]).normalized()
		_emit_quad(tool, ring_from[s], ring_to[s], ring_to[next], ring_from[next],
			color, outward)

	if cap_from:
		for s in sides:
			var next_from: int = (s + 1) % sides
			_emit_tri(tool, from_pos, ring_from[next_from], ring_from[s], color, -direction)
	if cap_to:
		for s in sides:
			var next_to: int = (s + 1) % sides
			_emit_tri(tool, to_pos, ring_to[s], ring_to[next_to], color, direction)


func _emit_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		color: Color, outward: Vector3) -> void:
	_emit_tri(tool, a, b, c, color, outward)
	_emit_tri(tool, a, c, d, color, outward)


## Плоская грань с явной нормалью и вершинным AO.
## Нормаль разворачивается по опорному вектору, поэтому меш не зависит от
## соглашения CW/CCW — тот же приём, что в terrain_winter_layout.gd.
func _emit_tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		color: Color, outward: Vector3) -> void:
	var face: Vector3 = (b - a).cross(c - a)
	if face.length_squared() < 1.0e-10:
		return
	face = face.normalized()
	if face.dot(outward) < 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
		face = -face
	var transformed_normal: Vector3 = (_lean * face).normalized()
	var corners: Array[Vector3] = [a, b, c]
	for corner in corners:
		tool.set_normal(transformed_normal)
		tool.set_color(_ambient(color, corner.y))
		tool.add_vertex(_lean * corner)


## Запечённое затенение к подножию: глубина без SSAO и без лишнего света.
func _ambient(color: Color, height: float) -> Color:
	var k: float = lerpf(AO_FLOOR, 1.0, clampf(height / _total_height, 0.0, 1.0))
	return Color(color.r * k, color.g * k, color.b * k, 1.0)


# ============================================================ материал и коллизия

## Один материал на все ели проекта. make_material() базы не мутируем:
## он может отдавать общий ресурс, и vertex_color_use_as_albedo испортил бы
## соседние пропы. Цвет живёт в вершинах, albedo — белый.
static func _material() -> StandardMaterial3D:
	if _surface_material != null:
		return _surface_material
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	material.metallic = 0.0
	# Юбки тонкие и видны снизу; culling выключаем осознанно, как в рельефе.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_surface_material = material
	return material


func _add_collision(body: Node3D) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = _trunk_radius * 1.6
	shape.height = _trunk_height
	var collision_shape := CollisionShape3D.new()
	collision_shape.name = "Shape"
	collision_shape.shape = shape
	collision_shape.position.y = _trunk_height * 0.5
	var static_body := StaticBody3D.new()
	static_body.name = "TrunkBody"
	static_body.add_child(collision_shape)
	body.add_child(static_body)
