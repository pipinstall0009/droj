class_name DebrisFactory
extends Node
## ============================================================================
## SAFE MEMORY LOW-POLY DEBRIS PHYSICS ENGINE (Zero Orphan Nodes Architecture)
## CLASS: DebrisFactory (Global Static Class Utility)
## ENGINE VERSION: Godot 4.x (Strict Memory Management Pipeline)
## ============================================================================
## Паттерн Deterministic Explicit Disposal: перед queue_free() родительского
## RigidBody3D фабрика принудительно освобождает дочерние MeshInstance3D /
## CollisionShape3D (.free()) и обнуляет ссылки на динамические ресурсы
## (mesh/shape) — ноль нод-сирот, ноль утечек RAM/VRAM при массовых взрывах.

## Максимально допустимый лимит нод в игре. Защита от перегрузки RAM/VRAM.
const MAXIMUM_SYSTEM_NODES_THRESHOLD: int = 450


## Статический метод сочного взрывного спавна физических обломков робота-ведьмака.
static func spawn_robot_shards(scene_tree: SceneTree, spawn_position: Vector3, shard_count: int = 6) -> void:
	# Defensive Programming: проверяем валидность дерева сцены.
	if not is_instance_valid(scene_tree) or not is_instance_valid(scene_tree.current_scene):
		return

	# Коммерческий аудит производительности: защищаем FPS при перегрузке сцены.
	var current_nodes_active: int = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	if current_nodes_active > MAXIMUM_SYSTEM_NODES_THRESHOLD:
		BugTracker.step("Debris factory skipped: node ceiling reached (%d active nodes)." % current_nodes_active)
		return

	for i in range(shard_count):
		var shard_body := RigidBody3D.new()
		var mesh_instance := MeshInstance3D.new()
		var collision_shape := CollisionShape3D.new()

		# Генерируем уникальный асимметричный low-poly осколок.
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(
			randf_range(0.14, 0.36),
			randf_range(0.14, 0.36),
			randf_range(0.14, 0.36)
		)

		# Коммерческий металлический материал с Glow-совместимым Emission.
		var shard_material := StandardMaterial3D.new()
		shard_material.albedo_color = Color(0.15, 0.16, 0.18) if randf() > 0.4 else Color(1.0, 0.18, 0.12)
		shard_material.metallic = 0.8
		shard_material.roughness = 0.35

		# Раскалённые осколки светятся — интегрируются с Glow в ночной сцене.
		if shard_material.albedo_color.r > 0.5:
			shard_material.emission_enabled = true
			shard_material.emission = Color(1.0, 0.14, 0.08)
			shard_material.emission_energy_multiplier = 3.5

		# Voxel-look: резкие рёбра без билинейного сглаживания (ретро-стиль).
		shard_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

		box_mesh.material = shard_material
		mesh_instance.mesh = box_mesh

		var box_shape := BoxShape3D.new()
		box_shape.size = box_mesh.size
		collision_shape.shape = box_shape

		# Собираем иерархию физического тела осколка.
		shard_body.add_child(mesh_instance)
		shard_body.add_child(collision_shape)

		# Осколки сталкиваются с миром (слой 1), не задевая роботов (слой 2).
		shard_body.collision_layer = 1
		shard_body.collision_mask = 1

		# Переопределяем физические свойства: осколки сочно прыгают и катятся.
		var physics_material := PhysicsMaterial.new()
		physics_material.bounce = 0.4
		physics_material.friction = 0.25
		shard_body.physics_material_override = physics_material

		# Интегрируем объект в активную 3D-сцену.
		scene_tree.current_scene.add_child(shard_body)
		shard_body.global_position = spawn_position + Vector3(
			randf_range(-0.25, 0.25),
			0.6,
			randf_range(-0.25, 0.25)
		)

		# Хаотичный направленный импульс взрыва.
		var impulse_vector := Vector3(
			randf_range(-5.5, 5.5),
			randf_range(4.0, 8.0),
			randf_range(-5.5, 5.5)
		)
		shard_body.apply_central_impulse(impulse_vector)
		shard_body.apply_torque_impulse(Vector3(
			randf_range(-2.5, 2.5),
			randf_range(-2.5, 2.5),
			randf_range(-2.5, 2.5)
		))

		# --- АЛГОРИТМ ДЕТЕРМИНИРОВАННОЙ ОЧИСТКИ ПАМЯТИ ---
		var lifetime_tween := shard_body.create_tween()
		lifetime_tween.tween_interval(randf_range(1.6, 2.8))
		lifetime_tween.tween_property(mesh_instance, "scale", Vector3.ZERO, 0.4).set_trans(Tween.TRANS_SINE)

		# Финальный колбэк гарантирует полное удаление дочерних нод из RAM/VRAM.
		# Используется Callable.bind() вместо лямбды — стабильно в static-контексте.
		lifetime_tween.tween_callback(_dispose_shard.bind(shard_body, mesh_instance, collision_shape))


## Детерминированное явное освобождение: вычищает меши/коллизии (.free()) и
## отвязывает контейнер (queue_free()). Вызывается по завершении жизни осколка.
static func _dispose_shard(shard_body: RigidBody3D, mesh_instance: MeshInstance3D, collision_shape: CollisionShape3D) -> void:
	if not is_instance_valid(shard_body):
		return
	# Принудительно вычищаем меши и коллизии до освобождения родителя.
	if is_instance_valid(mesh_instance):
		mesh_instance.mesh = null
		mesh_instance.free()
	if is_instance_valid(collision_shape):
		collision_shape.shape = null
		collision_shape.free()
	# Удаляем сам физический контейнер.
	shard_body.queue_free()