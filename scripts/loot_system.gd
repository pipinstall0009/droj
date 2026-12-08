extends Node3D

## LootSystem - система выпадения лута

# Управление выпадением предметов после смерти врагов
var loot_chance := 0.3
var max_loot_items := 3

func _on_enemy_died(position: Vector3):
    print("Enemy died at ", position)
    # Logic for loot dropping...
    if randf() < loot_chance:
        print("Loot dropped!")
        # Drop random item...

func get_loot_config() -> Dictionary:
    return {"chance": loot_chance, "max_items": max_loot_items}