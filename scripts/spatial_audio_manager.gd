extends Node3D

## SpatialAudioManager - пространственный аудио менеджер

# Управление 3D звуками в мире
var volume_level := 1.0
var autoplay := true

func play_3d_sound(sound_name: String, position: Vector3):
    print("Playing 3D sound: ", sound_name, " at ", position)
    # Play sound at 3D position...

func set_volume(level: float):
    volume_level = clamp(level, 0.0, 1.0)
    print("Volume set to ", volume_level)

func toggle_autoplay():
    autoplay = !autoplay
    print("Autoplay ", autoplay ? "enabled" : "disabled")