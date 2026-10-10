class_name EnemyStateStagger
extends EnemyState

var _knockback_velocity: Vector3 = Vector3.ZERO
var _duration: float = 0.0
var _timer: float = 0.0


func configure(velocity: Vector3, duration: float) -> void:
	_knockback_velocity = velocity
	_duration = duration
	_timer = 0.0


func enter() -> void:
	_timer = 0.0
	# Direct movement (bypass navmesh) for clean knockback arc
	_enemy.set_movement_intent(_knockback_velocity, false)
	_enemy.play_stagger_visual()


func physics_process(delta: float) -> void:
	_timer += delta
	# Decay knockback velocity over stagger duration (friction-like)
	var decay: float = maxf(0.0, 1.0 - _timer / maxf(_duration, 0.0001))
	_enemy.set_movement_intent(_knockback_velocity * decay, false)

	if _timer >= _duration:
		# Recover to CHASE if player still in aggro range, else PATROL
		var chase_sq: float = _enemy.CHASE_RANGE * _enemy.CHASE_RANGE
		if _distance_to_player_sq() < chase_sq:
			_machine.transition_to(EnemyStateMachine.State.CHASE)
		else:
			_machine.transition_to(EnemyStateMachine.State.PATROL)
