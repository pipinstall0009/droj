extends Node3D

## ItemInventoryManager - менеджер инвентаря

# Управление инвентарем игрока
var max_slots := 50
var current_slots := 0
var inventory := []

func add_item(item_id: String, amount: int = 1):
    if current_slots < max_slots:
        inventory.append({"id": item_id, "amount": amount})
        current_slots++
        print("Added ", item_id, " to inventory")
    else:
        print("Inventory full!")

func remove_item(item_id: String, amount: int = 1) -> bool:
    for i, item in enumerate(inventory):
        if item.id == item_id:
            if item.amount <= amount:
                inventory.remove_at(i)
            else:
                item.amount -= amount
            current_slots--
            return true
    return false

func get_inventory() -> Array:
    return inventory