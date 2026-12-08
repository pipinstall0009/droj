class_name PropModelSpawner
extends RefCounted
## Шов под подмену процедурных пропов готовыми 3D-моделями (вынесено из WorldBuilder).
## Пока файлов моделей нет — все пути пустые, и билдер строит процедурные версии.
## Куда класть файлы, какие нужны масштаб и опции импорта — docs/3d-asset-ingestion.md.

## Соответствие «логический проп → файл модели». Пустая строка означает, что проп
## строится процедурно, как раньше: файлов в проекте пока нет, поэтому поведение
## деревни не меняется до тех пор, пока путь здесь не заполнен.
const PROP_MODELS := {
	&"house": "",
	&"well": "",
	&"barrel": "",
	&"cart": "",
}

## Одноразовые уведомления об отсутствующих моделях: без флага предупреждение
## печаталось бы на каждый экземпляр пропа — в деревне их больше десятка.
static var _reported_missing_models: Dictionary = {}


## Ставит готовую модель вместо процедурной геометрии и сажает её на пол.
## Возвращает false, если модели нет или её не удалось загрузить, — тогда
## вызывающий строит процедурный вариант.
func spawn(world_node: Node3D, key: StringName, pos: Vector3, yaw: float,
		with_collider: bool = true) -> bool:
	var path: String = PROP_MODELS.get(key, "")
	if path.is_empty():
		return false
	if not ResourceLoader.exists(path):
		if not _reported_missing_models.has(key):
			_reported_missing_models[key] = true
			print("[WorldBuilder] модель пропа '%s' не найдена (%s) — строится процедурная версия" % [key, path])
		return false

	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return false
	var model: Node3D = scene.instantiate() as Node3D
	if model == null:
		return false

	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.add_child(model)
	world_node.add_child(body)

	# Точка опоры у экспортированных моделей почти всегда в центре, поэтому без
	# этой правки модель ушла бы под землю на половину высоты. Опускаем её по
	# фактическим габаритам мешей — чужие pivot'ы перестают быть проблемой уровня.
	var bounds := _node_aabb(model)
	model.position.y -= bounds.position.y

	if with_collider:
		var size := bounds.size
		if size.x > 0.01 and size.z > 0.01:
			var col := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			# 0.9 по горизонтали: модель не должна цеплять игрока за воздух вокруг себя.
			shape.size = Vector3(maxf(size.x * 0.9, 0.2), maxf(size.y, 0.2), maxf(size.z * 0.9, 0.2))
			col.shape = shape
			col.position.y = size.y * 0.5
			body.add_child(col)
	return true


## Габаритный ящик всех мешей узла в системе координат этого узла. Считаем по
## восьми углам: трансформация AABB не даёт ящика, выровненного по осям мира.
func _node_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var has_points := false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := node as MeshInstance3D
		if mesh_inst.mesh == null:
			continue
		var rel: Transform3D = root.global_transform.affine_inverse() * mesh_inst.global_transform
		var local_box := mesh_inst.get_aabb()
		for i in 8:
			var point: Vector3 = rel * local_box.get_endpoint(i)
			if has_points:
				result = result.expand(point)
			else:
				result = AABB(point, Vector3.ZERO)
				has_points = true
	return result
