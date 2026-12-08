extends Node3D

## Enemy - враг

var max_health := 100
var current_health := max_health

func take_damage(amount):
    current_health -= amount
    if current_health <= 0:
        queue_free()

func die():
    print("Enemy died")
    queue_free()