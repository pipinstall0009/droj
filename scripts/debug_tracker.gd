extends Node3D

## DebugTracker - отслеживание debug-информации

# Физический сенсор debug-данных для диагностики
var _print_timer := 0.0
var total_objects_spawned := 0
var total_damage_dealt := 0

func _process(delta):
    _print_timer += delta
    if _print_timer >= 1.0:
        _print_timer = 0.0
        print("FPS: ", Engine.get_frames_per_second())
        print("Objects spawned: ", total_objects_spawned)
        print("Total damage dealt: ", total_damage_dealt)

func register_spawned():
    total_objects_spawned++

func register_damage(amount):
    total_damage_dealt += amount

func get_print_timer() -> float:
    return _print_timer