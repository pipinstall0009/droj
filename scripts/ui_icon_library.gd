extends Node3D

##ui_icon_library - библиотека иконок интерфейса

# Центральная библиотека иконок для HUD и интерфейса
var icon_dash := preload("./icon_dash.svg")
var icon_attack := preload("./icon_attack.svg")
var icon_health := preload("./icon_health.svg")

func get_icon(icon_name: String) -> Texture2D:
    var icon = switch (icon_name):
        "dash": icon_dash
        "attack": icon_attack
        "health": icon_health
        null
    return icon