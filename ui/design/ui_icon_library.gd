extends Node
## ============================================================================
## ICON LIBRARY — автолоад: SVG-конвейер 24x24, штрих 2px. Имя → текстура.
## Отсутствующие ассеты не ломают UI: UIIcon рисует силуэт кодом.
## ============================================================================

const ICONS_DIR: String = "res://ui/icons/"
const ICON_NAMES: Array[StringName] = [
	&"thermometer", &"stamina", &"compass", &"map", &"quest", &"inventory",
	&"weight", &"marker_camp", &"marker_danger", &"marker_poi", &"check", &"lock",
]

var _icons: Dictionary[StringName, Texture2D] = {}

func _ready() -> void:
	for icon_name: StringName in ICON_NAMES:
		var path: String = ICONS_DIR + String(icon_name) + ".svg"
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				_icons[icon_name] = tex
			else:
				push_warning("[IconLibrary] Не текстура: %s" % path)
		# TODO: [ICON] положить %s.svg (сетка 24, штрих 2, currentColor)

func get_icon(icon_name: StringName) -> Texture2D:
	return _icons.get(icon_name)

func has_icon(icon_name: StringName) -> bool:
	return _icons.has(icon_name)
