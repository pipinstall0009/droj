extends Node3D

## InventoryGrid - сетка инвентаря

# Визуальная сетка для отображения инвентаря
var grid_size := Vector2(10, 10)
var slot_size := Vector2(50, 50)
var slots := []

func _process(delta):
    # Обновление сетки...
    pass

func add_slot(item: Dictionary, position: Vector2):
    if position.x >= 0 && position.x < grid_size.x && position.y >= 0 && position.y < grid_size.y:
        slots[position] = item
        print("Slot added at ", position)

func get_slot(position: Vector2) -> Dictionary:
    return slots.get(position, {"empty": true})