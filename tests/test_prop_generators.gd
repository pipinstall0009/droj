extends Node
## ============================================================================
## PROP GENERATORS TEST — чек-лист части 1 (без чанков/MultiMesh/света).
## Проверяет:
##   • детерминизм: один сид — один объект (трансформы, цвета, геометрия);
##   • разница между сидами;
##   • цвета материалов — только из палитры (±6% яркости допускается);
##   • emission — только тёплый акцент палитры;
##   • roughness 0.9–1.0, metallic = 0;
##   • снег сверху/сугробы есть у каждого объекта;
##   • джиттер применён к камню и бочке (меш стал ArrayMesh).
## Запуск: godot --headless --path . res://scenes/tests/test_prop_generators.tscn
## (exit code 0 = pass, 1 = fail).
## ============================================================================

const Palette := preload("res://scripts/world/props/palette.gd")
const TreeGenerator := preload("res://scripts/world/props/structure_tree_generator.gd")
const HouseGenerator := preload("res://scripts/world/props/structure_house_generator.gd")
const RockGenerator := preload("res://scripts/world/props/structure_rock_generator.gd")
const CrateGenerator := preload("res://scripts/world/props/structure_crate_generator.gd")
const CampfireGenerator := preload("res://scripts/world/props/campfire_generator.gd")
const LanternGenerator := preload("res://scripts/world/props/structure_lantern_generator.gd")

const COLOR_TOLERANCE := 0.08
const PALETTE_COLORS: Array[Color] = [
	Palette.SNOW, Palette.SNOW_SHADOW, Palette.WOOD_LIGHT, Palette.WOOD_DARK,
	Palette.STONE, Palette.PINE, Palette.WARM_LIGHT, Palette.EMBER,
]

var _failures: int = 0


func _ready() -> void:
	_check_generator("tree", TreeGenerator, 101, {})
	_check_generator("house", HouseGenerator, 201, {})
	_check_generator("rock", RockGenerator, 301, {})
	_check_generator("rock_large", RockGenerator, 302, { "use_large": true })
	_check_generator("crate", CrateGenerator, 401, {})
	_check_generator("barrel", CrateGenerator, 402, { "variant": &"barrel" })
	_check_generator("campfire", CampfireGenerator, 501, {})
	_check_generator("lantern", LanternGenerator, 601, {})

	if _failures == 0:
		print("[props-test] PASS: детерминизм, палитра, шершавость, снег и джиттер — ок")
		get_tree().quit(0)
	else:
		printerr("[props-test] FAILED: проблем — %d" % _failures)
		get_tree().quit(1)


func _check_generator(title: String, script: GDScript, seed_value: int,
		props: Dictionary) -> void:
	var first := _build(script, seed_value, props)
	var second := _build(script, seed_value, props)
	var other := _build(script, seed_value + 1, props)

	var sig_first := _signature(first)
	var sig_second := _signature(second)
	var sig_other := _signature(other)

	if sig_first != sig_second:
		_fail("детерминизм нарушен (%s)" % title)
	if sig_first == sig_other:
		_fail("разные сиды дают одинаковый объект (%s)" % title)

	_check_materials(first, title)
	_check_snow(first, title)

	if title in ["rock", "rock_large", "barrel"]:
		_check_jitter(first, title)

	for node in [first, second, other]:
		node.free()


func _build(script: GDScript, seed_value: int, props: Dictionary) -> Node3D:
	var gen: Node3D = script.new()
	gen.setup(seed_value)
	for key in props.keys():
		gen.set(key, props[key])
	gen.build()
	return gen


## Сигнатура объекта: имя+трансформ каждого меша, цвет материала и геометрия.
func _signature(node: Node3D) -> String:
	var parts := PackedStringArray()
	_collect_signature(node, parts)
	return "|".join(parts)


func _collect_signature(node: Node, parts: PackedStringArray) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var color := "nomat"
		if mi.material_override is StandardMaterial3D:
			color = (mi.material_override as StandardMaterial3D).albedo_color.to_html()
		var geometry_hash: String = str(mi.mesh.get_faces()) if mi.mesh != null else "nomesh"
		parts.append("%s:%s:%s:%s" % [mi.name, str(mi.transform), color, geometry_hash])
	for child in node.get_children():
		_collect_signature(child, parts)


func _check_materials(root: Node3D, title: String) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		if mat == null:
			_fail("нет StandardMaterial3D у %s (%s)" % [mi.name, title])
			continue
		if not _matches_palette(mat.albedo_color):
			_fail("цвет вне палитры у %s (%s): %s" % [mi.name, title, mat.albedo_color.to_html()])
		if mat.roughness < 0.899 or mat.roughness > 1.001:
			_fail("roughness %.2f вне 0.9–1.0 у %s (%s)" % [mat.roughness, mi.name, title])
		if mat.metallic != 0.0:
			_fail("metallic не ноль у %s (%s)" % [mi.name, title])
		if mat.emission_enabled and not _matches_color(mat.emission, Palette.WARM_LIGHT):
			_fail("emission не тёплый акцент у %s (%s)" % [mi.name, title])


func _check_snow(root: Node3D, title: String) -> void:
	var snow_nodes := root.find_children("Snow*", "", true, false)
	if snow_nodes.is_empty():
		_fail("нет снега (шапки/сугробов) у %s" % title)


func _check_jitter(root: Node3D, title: String) -> void:
	var target_name := "Rock" if title.begins_with("rock") else "Barrel"
	var part := root.get_node_or_null("Body/" + target_name) as MeshInstance3D
	if part == null:
		_fail("нет части %s у %s" % [target_name, title])
		return
	if not (part.mesh is ArrayMesh):
		_fail("джиттер не применён (меш не ArrayMesh) у %s" % title)


func _matches_palette(color: Color) -> bool:
	for palette_color in PALETTE_COLORS:
		if _matches_color(color, palette_color):
			return true
	return false


func _matches_color(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= COLOR_TOLERANCE \
		and absf(a.g - b.g) <= COLOR_TOLERANCE \
		and absf(a.b - b.b) <= COLOR_TOLERANCE


func _fail(message: String) -> void:
	printerr("[props-test] FAIL: " + message)
	_failures += 1
