extends Node3D

## DebugTracker - отслеживание debug-информации

# Физический сенсор debug-данных для диагностики
var debug_frame := 0
var total_objects_spawned := 0
var total_damage_dealt := 0

func _process(delta):
    debug_frame++
    print("Frame: ", debug_frame)

func register_spawned():
    total_objects_spawned++
    print("Objects spawned: ", total_objects_spawned)

func register_damage(amount):
    total_damage_dealt += amount
    print("Total damage dealt: ", total_damage_dealt)