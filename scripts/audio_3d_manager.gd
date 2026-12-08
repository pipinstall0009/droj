extends Node3D

## Audio3DManager - 3D аудио менеджер

# Управление 3D звуками в мире
var volume_level := 1.0
var reverb_enabled := false

func play_3d_sound(sound_name: String, position: Vector3):
    print("Playing ", sound_name, " at ", position)

func set_volume(level: float):
    volume_level = clamp(level, 0.0, 1.0)

func toggle_reverb(enabled: bool):
    reverb_enabled = enabled