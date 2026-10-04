extends RefCounted
## ============================================================================
## PLAYER MOVEMENT CONTROLLER — отвечает за РАСЧЁТ движения игрока:
##   input vector, направление (twin-stick относительно камеры), целевую
##   скорость по текущему состоянию FSM, dash-скорость.
## НЕ знает о врагах, не наносит урон, не обновляет UI, не управляет лутом и
## не создаёт камеру. Фактическую физику (move_and_slide, гравитацию, wall
## slide) применяет сам AdvancedPlayerController — это CharacterBody3D API.
## ============================================================================

const PlayerStateMachine := preload("res://scripts/player/player_state_machine.gd")

# --- Движение.
const MOVE_SPEED := 6.5
const GRAVITY := 22.0
# Wall Slide + Snappy Friction: плавное ускорение, жёсткое торможение и
# тангенциальное скольжение вдоль стен вместо залипания.
const ACCELERATION_GROUND: float = 14.0
const FRICTION_GROUND: float = 16.0
const WALL_SLIDE_FACTOR: float = 0.92

# --- Рывок (Fluid Dash).
const DASH_SPEED := 14.0


func get_gravity() -> float:
	return GRAVITY


func get_wall_slide_factor() -> float:
	return WALL_SLIDE_FACTOR


func get_input_dir() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Twin-Stick направление движения относительно МИРОВОЙ камеры (только yaw,
## без тангажа) — движение «от экрана», как в коммерческих слэшерах.
func compute_wish(input_dir: Vector2, cam_basis: Basis) -> Vector3:
	var forward := -cam_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_basis.x
	right.y = 0.0
	right = right.normalized()
	# -input_dir.y: в Godot y=-1 это "вверх" (W) — инвертируем в "вперёд".
	return (right * input_dir.x + forward * -input_dir.y).normalized()


## Возвращает новую velocity XZ по текущему состоянию FSM (velocity.y не трогает —
## гравитацию добавляет игрок). Параметр attack_phase — текущая подфаза ATTACK.
func apply_state_velocity(
	delta: float,
	state: PlayerStateMachine.State,
	current_velocity: Vector3,
	wish: Vector3,
	input_dir: Vector2,
	attack_phase: String,
	dash_dir: Vector3
) -> Vector3:
	var result := current_velocity
	match state:
		PlayerStateMachine.State.IDLE, PlayerStateMachine.State.MOVE:
			# Snappy Friction: плавное ускорение move_toward + жёсткий стоп
			# при отпускании клавиш (детерминированная физика, без инерции).
			if input_dir != Vector2.ZERO:
				result.x = move_toward(result.x, wish.x * MOVE_SPEED, ACCELERATION_GROUND * delta)
				result.z = move_toward(result.z, wish.z * MOVE_SPEED, ACCELERATION_GROUND * delta)
			else:
				result.x = move_toward(result.x, 0.0, FRICTION_GROUND * delta)
				result.z = move_toward(result.z, 0.0, FRICTION_GROUND * delta)
		PlayerStateMachine.State.ATTACK:
			# Anticipation: движение сильно замедлено (инерция замаха); Active/Recovery — стоя.
			var factor := 0.35 if attack_phase == "anticipation" else 0.0
			if input_dir != Vector2.ZERO:
				result.x = move_toward(result.x, wish.x * MOVE_SPEED * factor, ACCELERATION_GROUND * delta)
				result.z = move_toward(result.z, wish.z * MOVE_SPEED * factor, ACCELERATION_GROUND * delta)
			else:
				result.x = move_toward(result.x, 0.0, FRICTION_GROUND * 2.0 * delta)
				result.z = move_toward(result.z, 0.0, FRICTION_GROUND * 2.0 * delta)
		PlayerStateMachine.State.DASH:
			result.x = dash_dir.x * DASH_SPEED
			result.z = dash_dir.z * DASH_SPEED
		PlayerStateMachine.State.STUN:
			result.x = move_toward(result.x, 0.0, MOVE_SPEED * 10.0 * delta)
			result.z = move_toward(result.z, 0.0, MOVE_SPEED * 10.0 * delta)
		PlayerStateMachine.State.DEAD:
			result.x = 0.0
			result.z = 0.0
	return result