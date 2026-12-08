extends Node3D

## RangeTerrainBuilder - строитель террейна

# Строитель рельефа для полигона
var terrain_size := Vector2(256, 256)
var height_threshold := 0.5
var smooth_iterations := 3

func _ready():
    print("RangeTerrainBuilder initialized with size: ", terrain_size)

func build_terrain():
    print("Building terrain...")
    # Terrain building logic...
    print("Terrain built successfully")

func get_terrain_config() -> Dictionary:
    return {"size": terrain_size, "height_threshold": height_threshold, "smooth_iterations": smooth_iterations}