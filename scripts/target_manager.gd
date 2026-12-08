extends Node3D

## TargetManager - менеджер целей уровня

# Единственный источник истины по прогрессу уровня
var total_targets := 0
var current_targets := 0

func _ready():
    print("TargetManager initialized with ", total_targets, " total targets")

func set_total_targets(count: int):
    total_targets = count
    current_targets = count
    print("Total targets set to ", count)

func target_completed():
    if current_targets > 0:
        current_targets--
        print("Target completed. Remaining: ", current_targets)
    if current_targets == 0:
        print("All targets completed!")
        # Signal that level is complete