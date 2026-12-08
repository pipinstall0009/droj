extends Node3D

## DevBiomeWinterSetup -冬 biome отладка

# Отладочный инструмент настройки зимнего биома
var debug_show_grid := true
var grid_step := 10.0
var debug_spawn_points := false

func _process(delta):
    # Отладочный вывод...
    pass

func debug_draw_grid():
    print("Drawing debug grid step: ", grid_step)

func toggle_debug_spawns():
    debug_spawn_points = !debug_spawn_points
    print("Debug spawn points ", debug_spawn_points ? "enabled" : "disabled")