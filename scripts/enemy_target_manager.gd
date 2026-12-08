extends Node3D

## EnemyTargetManager - менеджер целей врагов

# Автоматический менеджер целей для врагов
var auto_target_enabled := true
var target_switch_cooldown := 2.0
var _last_target_switch := 0.0

func _process(delta):
    if auto_target_enabled and _last_target_switch > target_switch_cooldown:
        # Logic for automatic target switching...
        _last_target_switch = 0.0

func set_target(new_target):
    print("Target set to: ", new_target)

func get_nearest_target(position: Vector3) -> Node3D:
    print("Finding nearest target from ", position)
    return null