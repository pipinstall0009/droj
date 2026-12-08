extends Node3D

## ConfigManager - менеджер конфигурации

# Управление конфигурационными данными игры
var config_data := {
    "volume": 0.8,
    "vsync": true,
    "quality": "high"
}

func save_config():
    print("Config saved")

func load_config() -> Dictionary:
    return config_data

func set_config_value(key: String, value):
    config_data[key] = value
    print("Config updated: ", key, "=", value)