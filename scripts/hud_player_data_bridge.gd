extends Node3D

## HUDPlayerDataBridge - мост данных игрока для HUD

# Связывает данные игрока с интерфейсом HUD
var player_max_hp := 100
var player_current_hp := 100
var player_score := 0

func update_player_hp(current: float, max: float):
    player_current_hp = current
    player_max_hp = max
    print("Player HP updated: ", current, "/", max)

func update_player_score(amount: int):
    player_score += amount
    print("Player score updated: ", player_score)

func get_player_hp_ratio() -> float:
    return player_current_hp / player_max_hp