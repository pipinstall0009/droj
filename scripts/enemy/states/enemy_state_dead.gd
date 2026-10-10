class_name EnemyStateDead
extends EnemyState


func enter() -> void:
	# Full stop — no navmesh, no gravity response needed (on floor)
	_enemy.set_movement_intent(Vector3.ZERO, false)
	_enemy.velocity = Vector3.ZERO
	_enemy.play_death_visual()


func physics_process(_delta: float) -> void:
	pass  # dead enemies do not tick logic
