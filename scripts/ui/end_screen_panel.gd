class_name EndScreenPanel
extends SafeNode
## ============================================================================
## END SCREEN PANEL — экран смерти/победы (вынесено из ui_director_controller.gd).
##
## Общий экран конца игры: затемнение, заголовок и кнопки.
## Победа: «Заново» + «В главное меню» (терять нечего — прогресс уже записан).
## Смерть: «Загрузить последнее» (если есть сейвы) либо «Заново» (если сейвов
## нет) + «В главное меню». Мир замирает после анимации затемнения — сначала
## успевает проиграться падение/победный кадр. Повторный показ невозможен:
## гейт _shown.
## ============================================================================

var _dim: ColorRect
var _center: CenterContainer
var _title: Label
var _hint: Label
var _btn_load: Button
var _btn_menu: Button
var _btn_restart: Button
var _shown := false


## Строит скрытый экран внутри root. Вызывается один раз при инициализации UI.
func build(root: Control) -> void:
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_dim.visible = false
	root.add_child(_dim)

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.visible = false
	root.add_child(_center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	_center.add_child(box)

	# Плашка с заголовком и подсказкой — тот же язык, что у паузы и меню.
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UIStyle.plate_box(48.0))
	box.add_child(plate)

	var plate_column := VBoxContainer.new()
	plate_column.add_theme_constant_override("separation", 10)
	plate.add_child(plate_column)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", UIStyle.serif_font())
	UIStyle.style_label(_title, 56, Color(0.85, 0.28, 0.24), 6)
	plate_column.add_child(_title)

	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIStyle.style_label(_hint, 18, UIStyle.FONT_WARM, 3)
	plate_column.add_child(_hint)

	_btn_load = UIStyle.menu_button("ЗАГРУЗИТЬ ПОСЛЕДНЕЕ СОХРАНЕНИЕ")
	_btn_load.pressed.connect(_on_end_load)
	box.add_child(_btn_load)

	_btn_restart = UIStyle.menu_button("ЗАНОВО")
	_btn_restart.pressed.connect(GameFlow.start_new_game)
	box.add_child(_btn_restart)

	_btn_menu = UIStyle.menu_button("В ГЛАВНОЕ МЕНЮ")
	_btn_menu.pressed.connect(GameFlow.open_main_menu)
	box.add_child(_btn_menu)


## Показывает экран результата. win=false — смерть, win=true — победа.
func show_result(win: bool) -> void:
	if _shown:
		return
	_shown = true
	if win:
		_title.text = "ДЕРЕВНЯ ЧИСТА"
		_title.add_theme_color_override("font_color", Color(0.55, 0.9, 0.68))
		_hint.text = "Все цели уничтожены."
		_btn_load.visible = false
		_btn_restart.visible = true
	else:
		_title.text = "ВЫ ПОГИБЛИ"
		_title.add_theme_color_override("font_color", Color(0.9, 0.22, 0.18))
		_hint.text = "Мир замер. Что дальше?"
		var has_save: bool = SaveManager.has_any_save()
		_btn_load.visible = has_save
		_btn_restart.visible = not has_save
	_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_dim.visible = true
	_center.visible = true
	var tw := track_tween()
	tw.tween_property(_dim, "color:a", 0.86, 0.5)
	tw.tween_callback(func() -> void:
		# Мир замирает: UI живёт на PROCESS_MODE_ALWAYS, кнопки работают.
		get_tree().paused = true
	)


## Показан ли экран результата (гейт повторного показа).
func is_shown() -> bool:
	return _shown


func _on_end_load() -> void:
	var slot: int = SaveManager.most_recent_slot()
	if slot >= 0:
		GameFlow.continue_game(slot)
