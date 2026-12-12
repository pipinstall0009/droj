extends Node
## ============================================================================
## END PREVIEW — витрина экрана смерти/победы без прохождения мира.
##
##   godot --path . res://scenes/dev/shot_probe.tscn -- \
##     --scene=res://scenes/dev/end_preview.tscn --settle=1.6 --out=res://docs/screenshots/end_win.png
##   ... -- --scene=res://scenes/dev/end_preview.tscn --end=death
## ============================================================================

const DeathScreenScript := preload("res://ui/screens/death_screen.gd")
const VictoryScreenScript := preload("res://ui/screens/victory_screen.gd")

const BACKDROP := Color(0.05, 0.08, 0.12)


func _ready() -> void:
	var win: bool = true
	for arg in OS.get_cmdline_user_args():
		if arg == "--end=death":
			win = false
		elif arg == "--end=win":
			win = true

	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BACKDROP
	add_child(bg)

	# Показываем новый экран смерти/победы через единую систему HUDRoot.
	var screen: CanvasLayer
	if win:
		screen = VictoryScreenScript.new()
		screen.name = "VictoryScreen"
	else:
		screen = DeathScreenScript.new()
		screen.name = "DeathScreen"
	add_child(screen)

	await get_tree().process_frame
	screen.show_screen()
