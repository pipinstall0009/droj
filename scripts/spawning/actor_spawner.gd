extends Node3D

## ActorSpawner - спавн актёров

# Спавн игроков и врагов в мире
var total_enemies := 8
var player_spawned := false

func _ready():
    print("ActorSpawner initialized")
    if not player_spawned:
        spawn_player()
    spawn_enemies()

func spawn_player():
    player_spawned = true
    print("Player spawned")
    # Player spawn logic...

func spawn_enemies(count: int = -1):
    if count == -1:
        count = total_enemies
    print("Spawning ", count, " enemies")
    # Enemy spawn logic...
    for i in range(count):
        print("Enemy ", i, " spawned")