extends Node
## ============================================================================
## END PREVIEW — витрина экрана смерти/победы без прохождения мира.
##
##   godot --path . res://scenes/dev/shot_probe.tscn -- \
##     --scene=res://scenes/dev/end_preview.tscn --settle=1.6 --out=res://docs/screenshots/end_win.png
##   ... -- --scene=res://scenes/dev/end_preview.tscn --end=death
## ============================================================================

const UIDirectorScript := preload("res://scripts/ui_director_controller.gd")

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

	var ui := UIDirectorScript.new()
	ui.name = "UI"
	add_child(ui)

	await get_tree().process_frame
	# Легаси-виджеты в игре скрывает winter_biome._hide_legacy_hud().
	for widget in [ui.player_hp_bar, ui.hp_lag_bar, ui.player_hp_label,
			ui.hint_label, ui.coins_label, ui.dots_box, ui.blood_vignette,
			ui.controls_box, ui.target_panel, ui.rhythm_label, ui.blade_rect,
			ui.blade_rect.get_parent(), ui.context_toast]:
		if widget is CanvasItem:
			(widget as CanvasItem).visible = false

	ui.call("_show_end_screen", win)
