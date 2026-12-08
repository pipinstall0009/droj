extends Node3D

## DevPlayerEquipment - экипировка игрока

# Система экипировки и инвентаря игрока
var current_weapon := "sword"
var weapon_damage := 10
var armor_level := 1

func equip_weapon(weapon_name: String):
    current_weapon = weapon_name
    print("Equipped ", weapon_name)

func get_weapon_damage() -> float:
    return weapon_damage

func get_armor_level() -> int:
    return armor_level