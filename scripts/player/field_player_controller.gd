extends Node3D
class_name FieldPlayerController

## ============================================================================
# FieldPlayerController — Управление игроком в процедурной локации «Поле»
## ============================================================================
## Извлечено из TestFieldLocation (monolith). Обеспечивает перемещение,
## телепорт в зоны, сброс арены и взаимодействие с объектами.
## Зависимости: FieldWorldData, FieldEnums.
## ============================================================================

var walk_speed: float = 6.2
var sprint_speed: float = 10.8
var jump_velocity: float = 7.4
var camera_mode: int = FieldEnums.CameraMode.THIRD_PERSON

var _velocity: Vector3 = Vector3.ZERO
var _grounded: bool = false

func _init(parent: Node3D, world_data: FieldWorldData, audio_engine: ProceduralAudioEngine,
		camera_mode_param: int, walk_speed_param: float, sprint_speed_param: float,
		jump_velocity_param: float) -> void:
	walk_speed = walk_speed_param
	sprint_speed = sprint_speed_param
	jump_velocity = jump_velocity_param
	camera_mode = camera_mode_param


func _physics_process(delta: float) -> void:
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var wish: Vector3 = compute_wish(input_dir, global_transform.basis)
	var speed: float = Input.is_action_pressed("sprint") ? sprint_speed : walk_speed
	_velocity.x = lerp(_velocity.x, wish.x * speed, delta * 14.0)
	_velocity.z = lerp(_velocity.z, wish.z * speed, delta * 14.0)
	if _grounded and Input.is_action_just_pressed("jump"):
		_velocity.y = jump_velocity
	_velocity.y -= 22.0 * delta
	move_and_slide()


func compute_wish(input_dir: Vector2, cam_basis: Basis) -> Vector3:
	var forward: Vector3 = -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = cam_basis.x
	right.y = 0.0
	right = right.normalized()
	return (right * input_dir.x + forward * -input_dir.y).normalized()


## Телепортировать игрока в указанную зону (см. FieldEnums.ZoneType).
func teleport_to_zone(zone_id: int, world_data: FieldWorldData) -> void:
	match zone_id:
		FieldEnums.ZoneType.TEST_ARENA:
			global_position = Vector3(world_data.test_arena_center.x, 0.0, world_data.test_arena_center.y)
		FieldEnums.ZoneType.POND_SHORE:
			global_position = Vector3(world_data.pond_center.x, 0.0, world_data.pond_center.y)
		FieldEnums.ZoneType.ROCKY_RIDGE:
			global_position = Vector3(world_data.ridge_center.x, 0.0, world_data.ridge_center.y)
		FieldEnums.ZoneType.DIRT_PATH:
			global_position = Vector3(0.0, 0.0, 0.0)
		FieldEnums.ZoneType.WIND_CORRIDOR:
			var mid: Vector2 = world_data.wind_corridor_start + (world_data.wind_corridor_end - world_data.wind_corridor_start) * 0.5
			global_position = Vector3(mid.x, 0.0, mid.y)
		_:
			global_position = Vector3.ZERO
	var h: float = world_data.get_height_at(global_position.x, global_position.z)
	global_position.y = h + 0.5


## Сбросить тестовую арену (положение игрока в центр арены).
func reset_arena(world_data: FieldWorldData) -> void:
	teleport_to_zone(FieldEnums.ZoneType.TEST_ARENA, world_data)
	_velocity = Vector3.ZERO