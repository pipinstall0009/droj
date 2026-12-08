extends Node3D

## UILayoutScaleManager - менеджер масштабирования интерфейса

# Управление масштабированием элементов UI в зависимости от разрешения
var base_resolution := Vector2(1920, 1080)
var current_scale := 1.0

func _ready():
    current_scale = get_viewport().get_scale().x
    print("UI scale: ", current_scale)

func resize_viewport(new_size: Vector2):
    current_scale = new_size.x / base_resolution.x
    print("Resizing to: ", new_size, " scale: ", current_scale)