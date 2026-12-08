extends Node3D

## UIManager - менеджер интерфейса

# Управление состоянием UI элементов
var show_hp_bar := true
var show_minimap := false
var show_quest_log := false

func update_hp_display(current: float, max: float):
    print("HP: ", current, "/", max)

func toggle_minimap():
    show_minimap = !show_minimap
    print("Minimap ", show_minimap ? "enabled" : "disabled")

func update_quest_progress(current: float, total: float):
    print("Quest: ", current, "/", total)