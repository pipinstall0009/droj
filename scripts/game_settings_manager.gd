extends Node3D

## GameSettingsManager - менеджер настроек игры

# Управление настройками: качество, объем, VSYNC и т.д.
var quality_level := 2
var vsync_enabled := true
var volume_level := 0.8

func set_quality(level: int):
    quality_level = level
    print("Quality set to ", level)
    # Применение настроек качества...

func set_vsync(enabled: bool):
    vsync_enabled = enabled
    print("VSYNC ", enabled ? "enabled" : "disabled")

func set_volume(level: float):
    volume_level = clamp(level, 0.0, 1.0)
    print("Volume set to ", volume_level)

func get_quality_profile() -> Dictionary:
    return {"quality": quality_level, "vsync": vsync_enabled, "volume": volume_level}

func reset_to_defaults():
    quality_level = 2
    vsync_enabled = true
    volume_level = 0.8
    print("Settings reset to defaults")