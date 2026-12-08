@tool
extends SceneTree
## ============================================================================
## PROP BAKER — конвейер «процедурный генератор → GLB» (Путь Б).
##
## Зачем: генераторы перестают быть рантайм-кодом и становятся ИСХОЧНИКОМ
## моделей. Рантайм читает готовые .glb через уже существующий шов
## prop_model_spawner.gd / стример. Модели можно доводить в Blender.
##
## Запуск (headless, из корня проекта):
##   godot --headless --path . --script res://sandbox/prop_baker/export_props_to_glb.gd
##   ... -- --variants=3 --force
##   ... -- --only=tree,rock --dry-run
##   ... -- --out=res://assets/models/props --seed=20261208
##
## Контракт выхода (Forward+):
##   • один MeshInstance3D на проп, N поверхностей = N материалов (draw call);
##   • pivot нормализован: низ в y=0, центр по XZ — чужие pivot'ы не ломают уровень;
##   • коллизии, OmniLight3D, частицы ВЫРЕЗАНЫ (их ставит рантайм);
##   • ShaderMaterial не экспортируется в glTF — такие пропы помечены skip.
##
## Детерминизм: сид = mix(базовый_сид, key, variant). Два прогона дают байт-в-байт
## одинаковую геометрию; манифест хранит sha256 для кэш-инвалидации.
##
## ВАЖНО (sandbox): файл лежит вне рабочего конвейера и ничего не меняет в игре.
## Пути к генераторам — в CATALOG, при интеграции переносится в tools/.
## ============================================================================

const DEFAULT_OUT: String = "res://sandbox/prop_baker/out"
const MANIFEST_NAME: String = "prop_manifest.json"
const DEFAULT_SEED: int = 20261208
const MASK63: int = 0x7FFFFFFFFFFFFFFF

## Каталог: логический ключ → генератор. Ключи house/barrel совпадают с
## PROP_MODELS в prop_model_spawner.gd, остальные — для стримера и ориентиров.
const CATALOG: Array[Dictionary] = [
	{"key": "tree", "path": "res://scripts/world/props/structure_tree_generator.gd", "variants": 3},
	{"key": "tree_v2", "path": "res://sandbox/prop_baker/structure_tree_generator_v2.gd", "variants": 3},
	{"key": "rock", "path": "res://scripts/world/props/structure_rock_generator.gd", "variants": 3},
	{"key": "boulder_large", "path": "res://scripts/world/props/structure_rock_generator.gd", "variants": 2, "props": {"use_large": true}},
	{"key": "house", "path": "res://scripts/world/props/structure_house_generator.gd", "variants": 3},
	{"key": "crate", "path": "res://scripts/world/props/structure_crate_generator.gd", "variants": 2, "props": {"variant": &"crate"}},
	{"key": "barrel", "path": "res://scripts/world/props/structure_crate_generator.gd", "variants": 2, "props": {"variant": &"barrel"}},
	{"key": "lantern", "path": "res://scripts/world/props/structure_lantern_generator.gd", "variants": 2},
	{"key": "campfire", "path": "res://scripts/world/props/campfire_generator.gd", "variants": 2},
	{"key": "forest_oak", "path": "res://scripts/world/props/zones/zone_forest_oak_definition.gd", "variants": 3, "props": {"collision": false}},
	{"key": "forest_log", "path": "res://scripts/world/props/zones/zone_forest_log_definition.gd", "variants": 2},
	{"key": "forest_windfall", "path": "res://scripts/world/props/zones/zone_forest_windfall_definition.gd", "variants": 2},
	{"key": "ruin_column", "path": "res://scripts/world/props/zones/zone_ruin_column_definition.gd", "variants": 3},
	{"key": "ruin_rubble", "path": "res://scripts/world/props/zones/zone_ruin_rubble_definition.gd", "variants": 3},
	{"key": "ruin_arch", "path": "res://scripts/world/props/zones/zone_ruin_arch_definition.gd", "variants": 2},
	{"key": "ruin_tower", "path": "res://scripts/world/props/zones/zone_ruin_tower_definition.gd", "variants": 1},
	{"key": "swamp_reeds", "path": "res://scripts/world/props/zones/zone_swamp_reeds_definition.gd", "variants": 3},
	{"key": "swamp_snag", "path": "res://scripts/world/props/zones/zone_swamp_snag_definition.gd", "variants": 3},
	{"key": "swamp_puddle", "path": "res://scripts/world/props/zones/zone_swamp_puddle_definition.gd", "variants": 2},
	{"key": "swamp_boardwalk", "path": "res://scripts/world/props/zones/zone_swamp_boardwalk_definition.gd", "variants": 2},
	{"key": "swamp_altar", "path": "res://scripts/world/props/zones/zone_swamp_altar_definition.gd", "variants": 1},
	{"key": "gorge_arch", "path": "res://scripts/world/props/zones/zone_gorge_arch_definition.gd", "variants": 1},
	{"key": "gorge_boulder", "path": "res://scripts/world/props/zones/zone_gorge_boulder_definition.gd", "variants": 3},
	{"key": "field_grass", "path": "res://scripts/world/props/zones/zone_grass_definition.gd", "variants": 3},
	{"key": "field_fence", "path": "res://scripts/world/props/zones/zone_fence_definition.gd", "variants": 2},
	{"key": "field_beacon", "path": "res://scripts/world/props/zones/zone_beacon_definition.gd", "variants": 1},
	{"key": "perimeter_obelisk", "path": "res://scripts/world/props/zones/zone_perimeter_obelisk_definition.gd", "variants": 1},
	{"key": "swamp_mist", "path": "res://scripts/world/props/zones/zone_swamp_mist_definition.gd", "variants": 0,
		"skip": "ShaderMaterial не переносится в glTF — дымка остаётся процедурной"},
]

var _failures: Array[String] = []
var _baked: int = 0
var _skipped: int = 0


func _initialize() -> void:
	var opts: Dictionary = _parse_args()
	if opts.get("help", false):
		_print_usage()
		quit(0)
		return
	quit(_run(opts))


# --- CLI -------------------------------------------------------------------

func _parse_args() -> Dictionary:
	var opts: Dictionary = {
		"out": DEFAULT_OUT, "seed": DEFAULT_SEED, "variants": -1,
		"only": [], "force": false, "dry_run": false, "help": false,
	}
	for arg in OS.get_cmdline_user_args():
		if arg == "--force":
			opts["force"] = true
		elif arg == "--dry-run":
			opts["dry_run"] = true
		elif arg == "--help":
			opts["help"] = true
		elif arg.begins_with("--out="):
			opts["out"] = arg.trim_prefix("--out=")
		elif arg.begins_with("--seed="):
			opts["seed"] = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--variants="):
			opts["variants"] = maxi(int(arg.trim_prefix("--variants=")), 1)
		elif arg.begins_with("--only="):
			var list: Array = []
			for token in arg.trim_prefix("--only=").split(",", false):
				list.append(token.strip_edges())
			opts["only"] = list
	return opts


func _print_usage() -> void:
	print("prop baker: --out=<dir> --seed=<int> --variants=<n> --only=a,b --force --dry-run")


# --- Пайплайн --------------------------------------------------------------

func _run(opts: Dictionary) -> int:
	var out_dir: String = opts["out"]
	var manifest: Array[Dictionary] = []
	var only: Array = opts["only"]
	if not opts["dry_run"]:
		DirAccess.make_dir_recursive_absolute(out_dir)

	for entry: Dictionary in CATALOG:
		var key: String = entry["key"]
		if not only.is_empty() and not only.has(key):
			continue
		if entry.has("skip"):
			print("[SKIP] %s — %s" % [key, entry["skip"]])
			_skipped += 1
			continue
		var count: int = int(entry.get("variants", 1))
		if int(opts["variants"]) > 0:
			count = int(opts["variants"])
		for variant in count:
			var record: Dictionary = _bake_one(entry, variant, opts, out_dir)
			if not record.is_empty():
				manifest.append(record)

	if not opts["dry_run"] and not manifest.is_empty():
		_write_manifest(out_dir.path_join(MANIFEST_NAME), manifest, opts)
	_print_report(manifest, opts)
	return 1 if not _failures.is_empty() else 0


func _bake_one(entry: Dictionary, variant: int, opts: Dictionary, out_dir: String) -> Dictionary:
	var key: String = entry["key"]
	var file_name: String = "%s_v%d.glb" % [key, variant]
	var target: String = out_dir.path_join(file_name)
	var seed_value: int = _seed_for(int(opts["seed"]), key, variant)

	var prop: Node3D = _build_prop(entry, seed_value)
	if prop == null:
		_failures.append("%s_v%d: генератор не собрался" % [key, variant])
		return {}

	_strip_non_visual(prop)
	var parts: Array = []
	_collect_parts(prop, Transform3D.IDENTITY, parts)
	if parts.is_empty():
		prop.free()
		_failures.append("%s_v%d: нет геометрии" % [key, variant])
		return {}

	var bounds: AABB = _parts_bounds(parts)
	var offset := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	var mesh: ArrayMesh = _bake_mesh(parts, offset)
	prop.free()
	if mesh == null:
		_failures.append("%s_v%d: склейка не удалась" % [key, variant])
		return {}

	var stats: Vector2i = _mesh_stats(mesh)
	var record: Dictionary = {
		"key": key, "variant": variant, "seed": seed_value, "path": target,
		"surfaces": stats.x, "triangles": stats.y,
		"size": [bounds.size.x, bounds.size.y, bounds.size.z],
	}

	if opts["dry_run"]:
		print("[DRY]  %-18s v%d  surf=%d tris=%d" % [key, variant, stats.x, stats.y])
		_baked += 1
		return record

	if FileAccess.file_exists(target) and not opts["force"]:
		record["sha256"] = FileAccess.get_sha256(target)
		record["cached"] = true
		_skipped += 1
		return record

	var mi := MeshInstance3D.new()
	mi.name = "%s_v%d" % [key, variant]
	mi.mesh = mesh
	var host: Node = root
	if host != null:
		host.add_child(mi)
	var err: Error = _export_glb(mi, target)
	if host != null and mi.get_parent() == host:
		host.remove_child(mi)
	mi.free()
	if err != OK:
		_failures.append("%s_v%d: экспорт %s" % [key, variant, error_string(err)])
		return {}

	record["sha256"] = FileAccess.get_sha256(target)
	_baked += 1
	print("[BAKE] %-18s v%d  surf=%d tris=%d  -> %s" % [key, variant, stats.x, stats.y, file_name])
	return record


## Контракт генератора проверяется ДО вызова: чужие class_name в проекте
## расходятся с именами файлов, поэтому грузим по пути и валидируем методы.
func _build_prop(entry: Dictionary, seed_value: int) -> Node3D:
	var path: String = entry["path"]
	if not ResourceLoader.exists(path):
		_failures.append("нет файла: %s" % path)
		return null
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		_failures.append("не инстансируется: %s" % path)
		return null
	var node: Node = script.new()
	var prop: Node3D = node as Node3D
	if prop == null:
		if node != null:
			node.free()
		_failures.append("не Node3D: %s" % path)
		return null
	for name_key in entry.get("props", {}):
		if _has_property(prop, String(name_key)):
			prop.set(String(name_key), entry["props"][name_key])
	if prop.has_method("setup"):
		prop.call("setup", seed_value)
	if not prop.has_method("build"):
		prop.free()
		_failures.append("нет build(): %s" % path)
		return null
	prop.call("build")
	return prop


func _has_property(obj: Object, property_name: String) -> bool:
	for p in obj.get_property_list():
		if String(p["name"]) == property_name:
			return true
	return false


## В GLB идёт только визуал: физику и свет ставит рантайм, иначе каждый
## инстанс модели тащит за собой StaticBody и OmniLight.
func _strip_non_visual(node: Node) -> void:
	var doomed: Array[Node] = []
	for child in node.get_children():
		if child is Light3D or child is CollisionObject3D or child is GPUParticles3D \
				or child is CPUParticles3D or child is AudioStreamPlayer3D:
			doomed.append(child)
		else:
			_strip_non_visual(child)
	for child in doomed:
		child.get_parent().remove_child(child)
		child.free()


func _collect_parts(node: Node, xform: Transform3D, parts: Array) -> void:
	for child in node.get_children():
		var local: Transform3D = xform
		if child is Node3D:
			local = xform * (child as Node3D).transform
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				parts.append({"mesh": mi.mesh, "local": local, "material": _material_of(mi)})
		_collect_parts(child, local, parts)


func _material_of(mi: MeshInstance3D) -> Material:
	if mi.material_override != null:
		return mi.material_override
	if mi.mesh.get_surface_count() == 1:
		return mi.mesh.surface_get_material(0)
	return null


## Ключ эквивалентности как в mesh_merger_utils: цвет + эмиссия. Иначе
## make_material() с рандомной шероховатостью не даст склеить ничего.
func _material_key(material: Material) -> String:
	if material == null:
		return "none"
	var std := material as StandardMaterial3D
	if std == null:
		return "res:%d" % material.get_instance_id()
	return "std:%.3f,%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|%.2f|%s" % [
		std.albedo_color.r, std.albedo_color.g, std.albedo_color.b, std.albedo_color.a,
		std.emission.r, std.emission.g, std.emission.b,
		std.emission_energy_multiplier, str(std.emission_enabled),
	]


func _parts_bounds(parts: Array) -> AABB:
	var result := AABB()
	var started: bool = false
	for part: Dictionary in parts:
		var mesh: Mesh = part["mesh"]
		var local: Transform3D = part["local"]
		var box: AABB = mesh.get_aabb()
		for i in 8:
			var point: Vector3 = local * box.get_endpoint(i)
			if started:
				result = result.expand(point)
			else:
				result = AABB(point, Vector3.ZERO)
				started = true
	return result


## Одна поверхность на материал = один draw call. Порядок групп — по первому
## вхождению, поэтому результат детерминирован.
func _bake_mesh(parts: Array, offset: Vector3) -> ArrayMesh:
	var groups: Dictionary = {}
	var order: Array = []
	for part: Dictionary in parts:
		var key: String = _material_key(part["material"])
		if not groups.has(key):
			groups[key] = {"material": part["material"], "items": []}
			order.append(key)
		(groups[key]["items"] as Array).append(part)

	var result: ArrayMesh = null
	var shift := Transform3D(Basis.IDENTITY, -offset)
	for key in order:
		var group: Dictionary = groups[key]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any: bool = false
		for item: Dictionary in group["items"]:
			var mesh: Mesh = item["mesh"]
			var local: Transform3D = shift * (item["local"] as Transform3D)
			for surface in mesh.get_surface_count():
				st.append_from(mesh, surface, local)
				any = true
		if not any:
			continue
		st.index()
		st.set_material(group["material"])
		result = st.commit(result)
	return result


func _mesh_stats(mesh: ArrayMesh) -> Vector2i:
	var tris: int = 0
	for surface in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			tris += verts.size() / 3
		else:
			tris += indices.size() / 3
	return Vector2i(mesh.get_surface_count(), tris)


func _export_glb(node: Node3D, path: String) -> Error:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_scene(node, state)
	if err != OK:
		return err
	return doc.write_to_filesystem(state, path)


# --- Детерминизм и отчёт ---------------------------------------------------

func _seed_for(base_seed: int, key: String, variant: int) -> int:
	var h: int = (base_seed ^ ((key.hash() * 0x9E3779B1) & MASK63)) & MASK63
	h = ((h ^ (h >> 16)) * 0x7FEB352D) & MASK63
	h = (h ^ ((variant + 1) * 0x85EBCA6B)) & MASK63
	return (h ^ (h >> 15)) & MASK63


func _write_manifest(path: String, manifest: Array[Dictionary], opts: Dictionary) -> void:
	var payload: Dictionary = {
		"schema": 1,
		"base_seed": int(opts["seed"]),
		"generator": "sandbox/prop_baker/export_props_to_glb.gd",
		"props": manifest,
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_failures.append("манифест не записан: %s" % path)
		return
	file.store_string(JSON.stringify(payload, "  "))
	file.close()


func _print_report(manifest: Array[Dictionary], opts: Dictionary) -> void:
	print("\n=== ИТОГ: запечено %d, пропущено %d, ошибок %d ===" % [_baked, _skipped, _failures.size()])
	for failure in _failures:
		push_error("[BAKER] " + failure)
	if manifest.is_empty():
		return
	var total_tris: int = 0
	var worst: Dictionary = {}
	for record: Dictionary in manifest:
		total_tris += int(record["triangles"])
		if worst.is_empty() or int(record["surfaces"]) > int(worst["surfaces"]):
			worst = record
	print("треугольников суммарно: %d | худший по draw call: %s v%d (%d пов.)" % [
		total_tris, worst.get("key", "?"), int(worst.get("variant", 0)), int(worst.get("surfaces", 0)),
	])
	print("\n--- карта для prop_model_spawner.gd / стримера (вариант 0) ---")
	for record: Dictionary in manifest:
		if int(record["variant"]) == 0:
			print('\t&"%s": "%s",' % [record["key"], record["path"]])
	if opts["dry_run"]:
		print("\n(dry-run: файлы не записаны)")
