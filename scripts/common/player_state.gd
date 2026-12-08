extends RefCounted

## PlayerState - состояние игрока

# Сохранение и восстановление состояния игрока
var player_name := "Vedmak"
var player_level := 1
var experience := 0
var max_experience := 100

func level_up():
    if experience >= max_experience:
        player_level++
        experience = 0
        max_experience *= 1.5
        print("Player leveled up to ", player_level)

func add_experience(amount: int):
    experience += amount
    print("Gained ", amount, " experience")
    if experience >= max_experience:
        level_up()