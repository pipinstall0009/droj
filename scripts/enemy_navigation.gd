## ============================================================================
## ENEMY NAVIGATION SYSTEM — NavigationAgent3D + Obstacle Avoidance
## CLASS: EnemyNavigation (Utility attached to Enemy/Ghoul)
## ENGINE VERSION: Godot 4.x (NavigationServer3D + NavigationAgent3D)
## ============================================================================
## Управляет навигацией врагов через NavigationMesh.
## Враги обходят препятствия (здания, деревья, камни) и преследуют игрока.

const NAVIGATION_UPDATE_INTERVAL := 0.2  # сек между пересчётами пути
const ARRIVE_DISTANCE := 1.5             # расстояние для остановки
const OBSTACLE_AVOIDANCE_RADIUS := 3.0   # радиус обнаружения препятствий

var _agent: NavigationAgent3D
var _enemy: CharacterBody3D
var _nav_mesh: NavigationMesh
var _current_target: Vector3 = Vector3.ZERO
var _last_update_time := 0.0
var _obstacles: Array[Vector3] = []


func _init(enemy_node: CharacterBody3D) -> void:
	_enemy = enemy_node


func _ready() -> void:
	_setup_navigation_agent()
	BugTracker.step("EnemyNavigation ready for '%s'." % _enemy.name)


func _setup_navigation_agent() -> void:
	_agent = NavigationAgent3D.new()
	_agent.avoidance_enabled = true
	_agent.avoidance_quality = NavigationAgent3D.AVOIDANCE_QUALITY_HIGH
	_agent.path_deserialization_distance = 0.5
	_agent.update_interval = NAVIGATION_UPDATE_INTERVAL
	_agent.name = "NavigationAgent"
	_enemy.add_child(_agent)
	
	# Подписка на достижение точки.
	_agent.navigation_finished.connect(_on_navigation_finished)


func _physics_process(delta: float) -> void:
	# Обновлять путь каждые NAVIGATION_UPDATE_INTERVAL.
	_last_update_time += delta
	if _last_update_time >= NAVIGATION_UPDATE_INTERVAL:
		_last_update_time = 0.0
		_update_path()
	
	# Избегание препятствий.
	_avoid_obstacles(delta)


func _update_path() -> void:
	if not is_instance_valid(_enemy):
		return
	
	# Найти ближайшего живого игрока.
	var player := _get_nearest_player()
	if player == null:
		return
	
	_current_target = player.global_position
	
	# Установить цель навигации.
	_agent.target_position = _current_target
	
	# Получить ближайшую навигационную точку.
	var nearest_nav := NavigationServer3D.map_get_closest_point(
		_agent.get_navigation_map(),
		_enemy.global_position
	)
	
	var path := _agent.get_current_path()
	if not path.is_empty():
		var next_point := path[1] if path.size() > 1 else path[0]
		var direction := (next_point - _enemy.global_position).normalized()
		
		# Двигаться к следующей точке.
		var speed := 3.5  # скорость врага
		_enemy.velocity.x = direction.x * speed
		_enemy.velocity.z = direction.z * speed
		
		# Разворот к цели.
		var target_angle := atan2(direction.x, direction.z)
		_enemy.rotation.y = lerp_angle(_enemy.rotation.y, target_angle, delta * 8.0)
	else:
		# Нет навигационного мешка — простой chase.
		var to_player := (_current_target - _enemy.global_position).normalized()
		_enemy.velocity.x = to_player.x * 3.5
		_enemy.velocity.z = to_player.z * 3.5


func _avoid_obstacles(delta: float) -> void:
	# Raycast для обнаружения препятствий впереди.
	var space_state := _enemy.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.collision_mask = 1  # слой мира
	
	var shape := CapsuleShape3D.new()
	shape.height = 2.0
	shape.radius = 0.5
	query.set_shape(shape)
	
	# Проверка впереди.
	var forward := -_enemy.global_transform.basis.z
	query.transform = Transform3D(
		Basis(),
		_enemy.global_position + forward * 2.0
	)
	
	var result := space_state.intersect_shape(query, 1)
	if not result.is_empty():
		# Препятствие впереди — обход.
		var obstacle_pos := result[0].position as Vector3
		var to_obstacle := obstacle_pos - _enemy.global_position
		to_obstacle.y = 0.0
		
		# Обход слева или справа.
		var avoidance_dir := Vector3.ZERO
		if to_obstacle.x > 0:
			avoidance_dir = Vector3.FORWARD
		else:
			avoidance_dir = Vector3.BACK
		
		_enemy.velocity += avoidance_dir * 2.0 * delta


func _get_nearest_player() -> AdvancedPlayerController:
	var best_player: AdvancedPlayerController = null
	var best_dist := 50.0  # макс дистанция обнаружения
	
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as AdvancedPlayerController
		if player == null or not player.alive:
			continue
		
		var dist := (player.global_position - _enemy.global_position).length()
		if dist < best_dist:
			best_player = player
			best_dist = dist
	
	return best_player


func _on_navigation_finished() -> void:
	BugTracker.step("EnemyNavigation finished path for '%s'." % _enemy.name)


## Обновить навигационный мешок (вызывается при изменении уровня).
static func update_navigation_mesh(scene_tree: SceneTree) -> void:
	var navigation_mesh := NavigationMesh.new()
	navigation_mesh.mesh_type = NavigationMesh.TYPE_TRIANGLE_MESH
	navigation_mesh.cell_size = 0.5
	navigation_mesh.cell_height = 0.5
	navigation_mesh.wall_height = 4.0
	navigation_mesh.border_size = 2.0
	navigation_mesh.max_simplification_error = 1.0
	
	# Собрать все StaticBody3D из сцены.
	var current_scene := scene_tree.current_scene
	if current_scene == null:
		return
	
	var nav_poly := NavigationPolygonInstance.new()
	nav_poly.navigation_mesh = navigation_mesh
	
	# Вычислить навигационный мешок из геометрии мира.
	NavigationMeshGenerator.generate_from_navigation_mesh(
		navigation_mesh,
		current_scene,
		NavigationMeshGenerator.PROCEDURE_STATIC_AABB
	)
	
	BugTracker.step("Navigation mesh updated for scene.")
