extends Node3D

## PlayerQuery - система запросов игрока

# Поиск и запросы связанные с игроком
var target_search_radius := 50.0
var auto_search_enabled := true

func _ready():
    print("PlayerQuery initialized")
    auto_search_enabled = true

func find_nearby_enemies(position: Vector3) -> Array:
    print("Finding enemies near ", position)
    return []

func get_search_radius() -> float:
    return target_search_radius

func set_auto_search(enabled: bool):
    auto_search_enabled = enabled
    print("Auto search ", enabled ? "enabled" : "disabled")