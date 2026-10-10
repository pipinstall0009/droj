class_name EnemyStateChase
extends EnemyState

const REPATH_INTERVAL: float = 0.2
const AGGRO_HYSTERESIS: float = 1.2  # 10% leeway before losing aggro

var _repath_timer: float = 0.0


func enter() -> void:
	_repath_timer = 0.0
	var p: Node3D = _player()
	var nav: NavigationAgent3D = _enemy.get_nav_agent()
	if p != null and nav != null:
		nav.target_position = p.global_position


func physics_process(delta: float) -> void:
	var p: Node3D = _player()
	if p == null:
		_machine.transition_to(EnemyStateMachine.State.PATROL)
		return

	var dist_sq: float = _enemy.global_position.distance_squared_to(p.global_position)
	var chase_loss_sq: float = _enemy.CHASE_RANGE * _enemy.CHASE_RANGE * AGGRO_HYSTERESIS
	var attack_sq: float = _enemy.ATTACK_RANGE * _enemy.ATTACK_RANGE

	if dist_sq > chase_loss_sq:
		_machine.transition_to(EnemyStateMachine.State.PATROL)
		return

	# Only enter ATTACK if cooldown expired
	if dist_sq < attack_sq and _enemy.attack_ready <= 0.0:
		_machine.transition_to(EnemyStateMachine.State.ATTACK)
		return

	var nav: NavigationAgent3D = _enemy.get_nav_agent()
	if nav == null:
		return

	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = REPATH_INTERVAL
		nav.target_position = p.global_position

	if not nav.is_navigation_finished():
		var next_pos: Vector3 = nav.get_next_path_position()
		var dir: Vector3 = next_pos - _enemy.global_position
		dir.y = 0.0
		if dir.length_squared() > 0.0001:
			dir = dir.normalized()
			_enemy.set_movement_intent(dir * _enemy.speed, true)
			_enemy.face_direction(dir, delta, _enemy.MESH_TURN_RATE)
		else:
			_enemy.set_movement_intent(Vector3.ZERO, true)
	else:
		_enemy.set_movement_intent(Vector3.ZERO, true)
