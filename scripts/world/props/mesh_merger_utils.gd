extends RefCounted
## ============================================================================
## СКЛЕЙКА МЕШЕЙ ПО МАТЕРИАЛУ (2b-lite).
##
## Зачем: draw call в Godot = поверхность (материал), а не узел. Дерево из
## ствола и 3 ярусов кроны — 4 draw call; ярусы с ОДНОЙ хвойной краской
## сливаются в одну поверхность → 2. Дом с сугробами — 7 → 4.
##
## Что НЕ трогаем: коллизии (StaticBody3D), источники света, MultiMesh
## (у массовки своя батчёвка), детерминизм — склейка чистая и повторяемая.
##
## Два входа:
##   merge_parts()    — для прототипов массовки: [{mesh, local, material}]
##   merge_children() — для уже собранного уникального пропа (дерево узлов)
## ============================================================================


## Слить части прототипа с одинаковым материалом в одну поверхность.
## Возвращает новый массив частей; порядок групп — по первому вхождению,
## поэтому результат детерминирован.
static func merge_parts(parts: Array) -> Array:
	var groups: Dictionary = {}       # ключ материала -> { material, items }
	var order: Array = []             # порядок ключей первого вхождения
	for part in parts:
		var material: Variant = part["material"]
		var key: String = _material_key(material)
		if not groups.has(key):
			groups[key] = { "material": material, "items": [] }
			order.append(key)
		(groups[key]["items"] as Array).append(part)

	var result: Array = []
	for key in order:
		var group: Dictionary = groups[key]
		var items: Array = group["items"]
		if items.size() == 1:
			# Одиночную часть не трогаем: лишний SurfaceTool ни к чему.
			result.append(items[0])
			continue
		var mesh: ArrayMesh = _merge_meshes(items)
		if mesh == null:
			result.append_array(items)
			continue
		result.append({
			"mesh": mesh,
			"local": Transform3D.IDENTITY,
			"material": group["material"],
		})
	return result


## Слить MeshInstance3D внутри собранного пропа по материалу.
## Возвращает (draw call до, после) — для отчёта и теста бюджета.
static func merge_children(root: Node3D) -> Vector2i:
	var meshes: Array = []
	_collect_meshes(root, meshes)

	var before: int = 0
	for mi in meshes:
		before += _surface_count(mi)

	var groups: Dictionary = {}       # ключ материала -> { material, items }
	var order: Array = []
	for mi in meshes:
		var material: Variant = _material_of(mi)
		if material == null:
			continue                  # мультиповерхностный меш без override — пропускаем
		var key: String = _material_key(material)
		if not groups.has(key):
			groups[key] = { "material": material, "items": [] }
			order.append(key)
		(groups[key]["items"] as Array).append({
			"mesh": mi.mesh,
			"local": _transform_to_root(mi, root),
		})

	var created: int = 0
	var merged_groups: Dictionary = {}   # ключ материала -> true
	for key in order:
		var group: Dictionary = groups[key]
		var items: Array = group["items"]
		if items.size() < 2:
			continue                  # одиночная часть уже = 1 draw call
		var merged: ArrayMesh = _merge_meshes(items)
		if merged == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Merged_%d" % created
		mi.mesh = merged
		mi.material_override = group["material"]
		root.add_child(mi)
		merged_groups[key] = true
		created += 1

	# Исходные части удаляем ТОЛЬКО тех групп, которые реально склеились:
	# если SurfaceTool не смог — геометрия остаётся на месте.
	for mi in meshes:
		var material: Variant = _material_of(mi)
		if material == null:
			continue
		if not merged_groups.has(_material_key(material)):
			continue
		mi.get_parent().remove_child(mi)
		mi.free()

	var remaining: Array = []
	_collect_meshes(root, remaining)
	var after: int = 0
	for mi in remaining:
		after += _surface_count(mi)
	return Vector2i(before, after)


# ------------------------------------------------------------------ внутреннее

static func _collect_meshes(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		_collect_meshes(child, out)


static func _surface_count(mi: MeshInstance3D) -> int:
	if mi.mesh == null:
		return 0
	# Материал, назначенный узлом, рисует все поверхности; иначе — по числу
	# поверхностей с материалами.
	if mi.material_override != null:
		return 1
	return mi.mesh.get_surface_count()


## Материал части. null — если меш мультиповерхностный и материала нет:
## такую часть склеивать нельзя, потеряются материалы поверхностей.
static func _material_of(mi: MeshInstance3D) -> Variant:
	if mi.mesh == null:
		return null
	if mi.material_override != null:
		return mi.material_override
	if mi.mesh.get_surface_count() != 1:
		return null
	return mi.mesh.surface_get_material(0)


## Трансформ узла относительно root (проп ещё не в дереве сцены — идём по
## родителям вручную, global_transform тут не работает).
static func _transform_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			xf = (current as Node3D).transform * xf
		current = current.get_parent()
	return xf


## Ключ эквивалентности материала: у пропов каждый сугроб получает свой
## экземпляр StandardMaterial3D, а make_material ещё и рандомит roughness
## 0.9–1.0 — при сравнении по ссылке/шероховатости ничего не склеится.
## Склеиваем по цвету и эмиссии: в плоском low-poly разница 0.93/0.97
## невидима, а выигрыш — один draw call на группу.
static func _material_key(material: Variant) -> String:
	if material == null:
		return "none"
	if material is StandardMaterial3D:
		var m := material as StandardMaterial3D
		return "std:%.3f,%.3f,%.3f,%.3f|%.3f,%.3f,%.3f|%.2f|%s" % [
			m.albedo_color.r, m.albedo_color.g, m.albedo_color.b, m.albedo_color.a,
			m.emission.r, m.emission.g, m.emission.b,
			m.emission_energy_multiplier,
			str(m.emission_enabled),
		]
	return "res:%d" % material.get_instance_id()


## Собрать один ArrayMesh (одна поверхность на материал) из списка частей.
static func _merge_meshes(items: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any: bool = false
	for item in items:
		var mesh: Mesh = item["mesh"]
		if mesh == null:
			continue
		var local: Transform3D = item["local"]
		for surface in mesh.get_surface_count():
			st.append_from(mesh, surface, local)
			any = true
	if not any:
		return null
	st.index()
	return st.commit()
