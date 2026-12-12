class_name BossBar
extends Control
## ============================================================================
## БОСС-БАР. Появляется только по сигналу boss_encounter_started.
## Учитывает SettingsManager.reduce_motion для анимаций.
## ============================================================================

var _name_label: Label
var _hp_bar: ProgressBar
var _current_boss_name: String = ""
var _show_tween: Tween = null
var _hide_tween: Tween = null


func _ready() -> void:
	visible = false
	modulate.a = 0.0
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_top = 40
	custom_minimum_size = Vector2(400, 60)
	mouse_filter = Control.MOUSE_FILTER_IGNORE # Не блокирует клики

	_build_ui()
	_bind_signals()


func _build_ui() -> void:
	var panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 20)
	_name_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	vbox.add_child(_name_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(380, 14)
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	# Убираем стандартный текст Godot, оставляем чистую полосу (Sekiro style)
	vbox.add_child(_hp_bar)


func _bind_signals() -> void:
	EventBus.boss_encounter_started.connect(_on_boss_started)
	EventBus.boss_encounter_ended.connect(_on_boss_ended)
	# Слушаем урон только если босс активен
	EventBus.enemy_damaged.connect(_on_enemy_damaged)


func _on_boss_started(boss_name: String, max_hp: float) -> void:
	_current_boss_name = boss_name
	_name_label.text = boss_name
	_hp_bar.max_value = max_hp
	_hp_bar.value = max_hp

	if _hide_tween != null and _hide_tween.is_valid():
		_hide_tween.kill()

	visible = true
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()

	_show_tween = create_tween()
	var duration := 0.3 if not SettingsManager.reduce_motion else 0.0
	_show_tween.tween_property(self, "modulate:a", 1.0, duration) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func _on_boss_ended() -> void:
	_current_boss_name = ""
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()

	if _hide_tween != null and _hide_tween.is_valid():
		_hide_tween.kill()

	_hide_tween = create_tween()
	var duration := 0.5 if not SettingsManager.reduce_motion else 0.0
	_hide_tween.tween_property(self, "modulate:a", 0.0, duration) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_hide_tween.tween_callback(func():
		visible = false
	)


func _on_enemy_damaged(enemy: Node3D, current_hp: float, _max_hp: float) -> void:
	if not visible or _current_boss_name.is_empty():
		return
	# Проверяем, что это тот же босс (по имени или группе)
	if enemy.name == _current_boss_name or enemy.is_in_group("boss"):
		_hp_bar.value = current_hp
