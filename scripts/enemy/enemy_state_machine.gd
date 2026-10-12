class_name EnemyStateMachine
extends RefCounted

enum State { PATROL, CHASE, ATTACK, STAGGER, DEAD }

var current_state: int = State.PATROL

var _enemy: Enemy = null
var _state_patrol: EnemyStatePatrol = null
var _state_chase: EnemyStateChase = null
var _state_attack: EnemyStateAttack = null
var _state_stagger: EnemyStateStagger = null
var _state_dead: EnemyStateDead = null


func _init(enemy: Enemy) -> void:
	_enemy = enemy
	_state_patrol = EnemyStatePatrol.new()
	_state_chase = EnemyStateChase.new()
	_state_attack = EnemyStateAttack.new()
	_state_stagger = EnemyStateStagger.new()
	_state_dead = EnemyStateDead.new()
	_state_patrol.initialize(enemy, self)
	_state_chase.initialize(enemy, self)
	_state_attack.initialize(enemy, self)
	_state_stagger.initialize(enemy, self)
	_state_dead.initialize(enemy, self)


## Запуск машины: вход в начальное состояние ровно один раз.
## Отдельный метод, потому что transition_to() намеренно игнорирует переход
## в уже текущее состояние (защита от повторного enter/exit).
func start() -> void:
	var initial: EnemyState = _get_state(current_state)
	if initial != null:
		initial.enter()


func transition_to(new_state: int) -> void:
	if new_state == current_state:
		return
	var old_state: EnemyState = _get_state(current_state)
	var next_state: EnemyState = _get_state(new_state)
	if old_state == null or next_state == null:
		BugTracker.dump_critical_error(
			"EnemyStateMachine: invalid state transition %d -> %d" % [current_state, new_state],
			"enemy_state_machine.gd"
		)
		return
	old_state.exit()
	var from: int = current_state
	current_state = new_state
	next_state.enter()
	BugTracker.step(
		"Enemy#%d FSM: %d -> %d" % [_enemy.get_instance_id(), from, new_state]
	)


func physics_process(delta: float) -> void:
	var s: EnemyState = _get_state(current_state)
	if s != null:
		s.physics_process(delta)


func begin_stagger(velocity: Vector3, duration: float) -> void:
	_state_stagger.configure(velocity, duration)
	transition_to(State.STAGGER)


func _get_state(state: int) -> EnemyState:
	match state:
		State.PATROL:
			return _state_patrol
		State.CHASE:
			return _state_chase
		State.ATTACK:
			return _state_attack
		State.STAGGER:
			return _state_stagger
		State.DEAD:
			return _state_dead
		_:
			return null


func dispose() -> void:
	if _state_patrol != null:
		_state_patrol.dispose()
	if _state_chase != null:
		_state_chase.dispose()
	if _state_attack != null:
		_state_attack.dispose()
	if _state_stagger != null:
		_state_stagger.dispose()
	if _state_dead != null:
		_state_dead.dispose()
	_state_patrol = null
	_state_chase = null
	_state_attack = null
	_state_stagger = null
	_state_dead = null
	_enemy = null
