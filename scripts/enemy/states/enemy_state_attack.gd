class_name EnemyStateAttack
extends EnemyState

const ATTACK_WINDUP: float = 0.2
const ATTACK_RECOVERY: float = 0.25
const ATTACK_CANCEL_RANGE_MULTIPLIER: float = 2.5

var _attack_timer: float = 0.0
var _has_dealt_damage: bool = false


func enter() -> void:
	_attack_timer = 0.0
	_has_dealt_damage = false
	# Commit cooldown on enter — prevents attack spam via cancel-reentry
	_enemy.attack_ready = _enemy.ATTACK_COOLDOWN
	_enemy.set_movement_intent(Vector3.ZERO, false)
	# Snap face to player on swing start
	var p: Node3D = _player()
	if p != null:
		var dir: Vector3 = p.global_position - _enemy.global_position
		dir.y = 0.0
		if dir.length_squared() > 0.0001:
			_enemy.face_direction(dir.normalized(), 0.016, _enemy.MESH_TURN_RATE * 2.0)


func physics_process(delta: float) -> void:
	_attack_timer += delta

	# Active frame: deal damage once
	if not _has_dealt_damage and _attack_timer >= ATTACK_WINDUP:
		_has_dealt_damage = true
		_deal_damage()

	# Cancel if player fled during windup (before damage applied)
	if not _has_dealt_damage:
		var dist_sq: float = _distance_to_player_sq()
		var cancel_sq: float = _enemy.ATTACK_RANGE * _enemy.ATTACK_RANGE * ATTACK_CANCEL_RANGE_MULTIPLIER
		if dist_sq > cancel_sq or dist_sq == INF:
			_machine.transition_to(EnemyStateMachine.State.CHASE)
			return

	# End of attack cycle -> back to CHASE
	if _attack_timer >= ATTACK_WINDUP + ATTACK_RECOVERY:
		_machine.transition_to(EnemyStateMachine.State.CHASE)
		return


func _deal_damage() -> void:
	var p: Node3D = _player()
	if p == null:
		return
	if not (p is AdvancedPlayerController):
		return
	var player: AdvancedPlayerController = p as AdvancedPlayerController
	player.take_damage(_enemy.damage, _enemy.global_position)
