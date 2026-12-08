extends Node3D

## DayCycle - цикл дня и ночи

# Система цикла дня/ночи для мира
var current_time := 0.0
time_factor := 1.0

func _process(delta):
    current_time += delta * time_factor
    # Cycle day/night...
    print("Current time: ", current_time)

func get_time_of_day() -> float:
    return current_time % 24.0