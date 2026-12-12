extends Node
## ============================================================================
## PAUSE PREVIEW — витрина паузы без запуска мира.
## Нужна, чтобы смотреть стиль экрана на паузе снимком:
##   godot --path . res://scenes/dev/shot_probe.tscn -- \
##     --scene=res://scenes/dev/pause_preview.tscn --settle=1.2 --out=res://docs/screenshots/pause.png
## ============================================================================

const PauseScreenScript := preload("res://ui/screens/pause_screen.gd")

## Подложка вместо 3D-сцены: пауза всё равно перекрывает кадр затемнением.
const BACKDROP := Color(0.05, 0.08, 0.12)


func _ready() -> void:
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BACKDROP
	add_child(bg)

	# Показываем новый экран паузы через единую систему HUDRoot.
	var screen := PauseScreenScript.new()
	screen.name = "PauseScreen"
	add_child(screen)

	await get_tree().process_frame
	screen.show_screen()
