extends Node3D

## EnvironmentWinterSetup - зимняя среда

# Настройка зимней среды и атмосферы
var fog_distance := 50.0
var snow_particle_chance := 0.1
var winter_music := preload("res://audio/winter_music.ogg")

func _ready():
    print("EnvironmentWinterSetup initialized")
    get_viewport().set_bg_color(Color(0.8, 0.9, 1.0))
    get_world_3d().set_environment_fog_distance(fog_distance)

func setup_winter_effects():
    print("Setting up winter effects...")
    # Particle system setup...
    print("Winter effects ready")

func get_environment_settings() -> Dictionary:
    return {"fog_distance": fog_distance, "snow_chance": snow_particle_chance}