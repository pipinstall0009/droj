extends Node
## ============================================================================
## PAUSE PREVIEW — витрина паузы без запуска мира.
## Нужна, чтобы смотреть стиль экрана на паузе снимком:
##   godot --path . res://scenes/dev/shot_probe.tscn -- \
##     --scene=res://scenes/dev/pause_preview.tscn --settle=1.2 --out=res://docs/screenshots/pause.png
## ============================================================================

const UIDirectorScript := preload("res://scripts/ui_director_controller.gd")

## Подложка вместо 3D-сцены: пауза всё равно перекрывает кадр затемнением.
const BACKDROP := Color(0.05, 0.08, 0.12)


func _ready() -> void:
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BACKDROP
	add_child(bg)

	var ui := UIDirectorScript.new()
	ui.name = "UI"
	add_child(ui)

	await get_tree().process_frame
	# Показываем паузу напрямую: гейт состояния в этой витрине не нужен.
	ui.pause_dim.visible = true
	ui.pause_plate.visible = true
	ui.pause_title.visible = true
	ui.pause_hint.visible = true
	ui.pause_menu_box.visible = true

	# Легаси-виджеты UIDirector в игре скрывает winter_biome._hide_legacy_hud().
	# В витрине повторяем это, иначе кадр не показывает реальный вид паузы.
	for widget in [ui.player_hp_bar, ui.hp_lag_bar, ui.player_hp_label,
			ui.hint_label, ui.coins_label, ui.dots_box, ui.blood_vignette,
			ui.controls_box, ui.target_panel, ui.rhythm_label, ui.blade_rect,
			ui.blade_rect.get_parent(), ui.context_toast]:
		if widget is CanvasItem:
			(widget as CanvasItem).visible = false
