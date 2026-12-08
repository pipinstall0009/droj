extends Node

## GlobalEventBus - глобальный.event bus

# Central event system for decoupling game systems
signal player_died
signal enemy_killed
signal target_completed
signal game_paused
signal game_unpaused

func _ready():
    print("GlobalEventBus initialized")
    emit_signal("game_started")