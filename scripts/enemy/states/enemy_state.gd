class_name EnemyState
extends RefCounted

var _enemy: Enemy = null
var _machine: EnemyStateMachine = null


func initialize(enemy: Enemy, machine: EnemyStateMachine) -> void:
	_enemy = enemy
	_machine = machine


func enter() -> void:
	pass


func exit() -> void:
	pass


func physics_process(_delta: float) -> void:
	pass


func dispose() -> void:
	_enemy = null
	_machine = null


# --- Shared helpers for subclasses (zero alloc) ---
func _player() -> Node3D:
	if _enemy == null:
		return null
	return _enemy.get_player()


func _distance_to_player_sq() -> float:
	var p: Node3D = _player()
	if p == null:
		return INF
	return _enemy.global_position.distance_squared_to(p.global_position)
