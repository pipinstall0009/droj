extends Node
## ============================================================================
## ENTERPRISE GAME STATE MANAGER (Application-Level FSM)
## CLASS: GameStateManager (Registered as AutoLoad)
## ============================================================================
## Центральный контроллер состояний приложения и UI:
## BOOT -> MAIN_MENU -> GAMEPLAY <-> PAUSE_MENU -> GAME_OVER.
## Pause потокобезопасный: get_tree().paused + PROCESS_MODE_ALWAYS у UI.

signal state_changed(new_state: GameState)

enum GameState { BOOT, MAIN_MENU, GAMEPLAY, PAUSE_MENU, GAME_OVER }

# Имена состояний по индексу enum — без аллокации GameState.keys() на переход.
const STATE_NAMES: Array[String] = ["BOOT", "MAIN_MENU", "GAMEPLAY", "PAUSE_MENU", "GAME_OVER"]

var state: GameState = GameState.BOOT


func _ready() -> void:
	# Autoload обязан работать даже при паузе (get_tree().paused = true).
	process_mode = PROCESS_MODE_ALWAYS
	BugTracker.step("GameStateManager initialized. Current state: BOOT.")


## Единственная точка перехода между состояниями приложения.
func change_state(new_state: GameState) -> void:
	if state == new_state:
		return
	var old_name: String = STATE_NAMES[state]
	state = new_state
	var new_name: String = STATE_NAMES[new_state]
	BugTracker.step("Game state transition: %s -> %s." % [old_name, new_name])

	# Пауза включается/выключается централизованно (UI живёт на PROCESS_MODE_ALWAYS).
	match new_state:
		GameState.PAUSE_MENU:
			get_tree().paused = true
		_:
			get_tree().paused = false

	state_changed.emit(new_state)


## Является ли игра логически активной (не пауза, не меню).
func is_gameplay_active() -> bool:
	return state == GameState.GAMEPLAY