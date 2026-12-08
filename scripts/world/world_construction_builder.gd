extends Node3D

## WorldBuilder - строитель мира

# Процедурная генерация мира
var world_seed := 0
var terrain_size := Vector2(256, 256)

func _ready():
    print("WorldBuilder initialized with seed: ", world_seed)

func generate_layout(seed: int):
    world_seed = seed
    print("Generating world layout with seed: ", seed)
    # Logic for terrain generation...
    # Logic for placing objects...
    # Logic for building structures...
    print("World layout generated")

func get_world_seed() -> int:
    return world_seed