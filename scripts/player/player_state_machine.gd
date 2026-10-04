extends RefCounted
## ============================================================================
## PLAYER STATE MACHINE — отвечает ТОЛЬКО за текущее состояние игрока,
## переходы между состояниями и события входа/выхода.
## Состояния: IDLE / MOVE / ATTACK / DASH / STUN / DEAD (имена сохранены).
## НЕ содержит физику, animation playback, урон, UI и создание узлов —
## это остаётся в AdvancedPlayerController. Поведение (что делать в каждом
## состоянии) решает игрок; FSM лишь хранит состояние и эмитит переходы.
## ============================================================================

signal state_changed(from_state: State, to_state: State)

enum State { IDLE, MOVE, ATTACK, DASH, STUN, DEAD }

var current_state: State = State.IDLE


func get_state() -> State:
	return current_state


## Переход в новое состояние. Возвращает true, если переход реально произошёл.
func set_state(new_state: State) -> bool:
	if current_state == new_state:
		return false
	var old := current_state
	current_state = new_state
	state_changed.emit(old, new_state)
	return true


## Разрешено ли начать рывок в текущем состоянии. Dash отменяет замах/активную
## атаку (это подтверждает сам игрок), поэтому разрешён в боевых состояниях.
func can_dash() -> bool:
	return current_state == State.IDLE \
		or current_state == State.MOVE \
		or current_state == State.ATTACK


## Может ли игрок атаковать из текущего состояния. ATTACK допускается только
## при комбо-продолжении в recovery — это доп. проверка фазы в игроке.
func can_attack() -> bool:
	return current_state == State.IDLE \
		or current_state == State.MOVE \
		or current_state == State.ATTACK