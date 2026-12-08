extends Node3D

## BiomeWinterSetup - настройка зимнего биома

# Настройка зимнего ландшафта и объектов
var snow_density := 0.8
var ice_chance := 0.3
var frozen_trees := preload("res://models/snow_tree.glb")

func _ready():
    print("BiomeWinterSetup initialized with snow density: ", snow_density)

func generate_winter_terrain():
    print("Generating winter terrain...")
    # Terrain generation logic...
    print("Winter terrain generated")

func get_biome_settings() -> Dictionary:
    return {"snow_density": snow_density, "ice_chance": ice_chance}