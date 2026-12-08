extends Node3D

## EnemyNavigation - навигация врагов

# Навигация и движение врагов по пути
var speed := 3.0
var path_points := []
var current_point_index := 0

func _process(delta):
    if path_points.size() > 0:
        # Logic for following path...
        pass

func set_path(new_points: Array):
    path_points = new_points
    current_point_index = 0
    print("Path set with ", path_points.size(), " points")