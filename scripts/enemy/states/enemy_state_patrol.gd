class_name EnemyStatePatrol
extends EnemyState

const WANDER_RADIUS: float = 7.0
const WANDER_PICK_COOLDOWN: float = 2.5
const PATROL_SPEED_FACTOR: float = 0.6  # 60% speed during patrol
const LOOKAROUND_INTERVAL: float = 3.0  # Seconds between random lookarounds

var _wander_target: Vector3 = Vector3.ZERO
var _wander_timer: float = 0.0
var _has_wander_target: bool = false
var _lookaround_timer: float = 0.0
var _patrol_speed_factor: float = PATROL_SPEED_FACTOR

func enter() -> void:
	_has_wander_target = false
	_wander_timer = 0.0
	_lookaround_timer = randf() * LOOKAROUND_INTERVAL  # Stagger lookarounds
	_patrol_speed_factor = randf_range(0.4, 0.8)  # Random patrol speed per enemy

func physics_process(delta: float) -> void:
	# Aggro check (squared — no sqrt in hot path)
	var chase_sq: float = _enemy.CHASE_RANGE * _enemy.CHASE_RANGE
	if _distance_to_player_sq() < chase_sq:
		_machine.transition_to(EnemyStateMachine.State.CHASE)
		return

	var nav: NavigationAgent3D = _enemy.get_nav_agent()
	if nav == null:
		_enemy.set_movement_intent(Vector3.ZERO, false)
		return

	# Random lookaround behavior
	_lookaround_timer += delta
	if _lookaround_timer >= LOOKAROUND_INTERVAL:
		_lookaround_timer = 0.0
		_trigger_lookaround()
	
	_wander_timer -= delta
	# Без навмеша is_navigation_finished() не срабатывает, поэтому цель считается
	# достигнутой и по фактическому расстоянию — иначе NPC стоит на одной точке.
	var arrive_sq: float = _enemy.NAV_ARRIVE_DISTANCE * _enemy.NAV_ARRIVE_DISTANCE
	var arrived: bool = _has_wander_target \
			and _enemy.global_position.distance_squared_to(_wander_target) <= arrive_sq
	if not _has_wander_target or _wander_timer <= 0.0 or arrived or nav.is_navigation_finished():
		_pick_wander_target()
		_wander_timer = WANDER_PICK_COOLDOWN
		nav.target_position = _wander_target

	if _has_wander_target:
		var dir: Vector3 = _enemy.get_move_direction(_wander_target)
		if dir != Vector3.ZERO:
			# Apply patrol speed factor for variety
			_enemy.set_movement_intent(dir * _enemy.speed * _patrol_speed_factor, true)
			_enemy.face_direction(dir, delta, _enemy.MESH_TURN_RATE)
		else:
			_enemy.set_movement_intent(Vector3.ZERO, true)
	else:
		_enemy.set_movement_intent(Vector3.ZERO, true)

func _pick_wander_target() -> void:
	var origin: Vector3 = _enemy.global_position
	var angle: float = randf() * TAU
	var r: float = randf_range(2.0, WANDER_RADIUS)  # Avoid center (too close)
	_wander_target = origin + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
	_has_wander_target = true

func _trigger_lookaround() -> void:
	# Brief pause to "look around" - adds life to patrol behavior
	var pause_duration: float = randf_range(0.5, 1.5)
	_wander_timer = pause_duration  # Interrupt movement briefly
