extends Node3D

## DevWinterSceneSetup - настройка зимней сцены для игры

# Подключает gameplay композит к зимней сцене
@onready var gameplay_systems: GameplaySystems = $GameplaySystems

func _ready():
    gameplay_systems.enable_all_systems(true)
    print("Winter scene gameplay systems enabled")

func disable_all_systems():
    gameplay_systems.enable_all_systems(false)
    print("Winter scene gameplay systems disabled")